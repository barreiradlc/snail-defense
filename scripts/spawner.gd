extends Node3D

signal wave_ended
signal snail_spawned(snail)

@export var snail_scene: PackedScene

var _wave:            int   = 0
var _snails_to_spawn: int   = 0
var _spawn_timer:     float = 0.0
var _spawn_interval:  float = 1.5
var _active_snails:   int   = 0
var _spawning:        bool  = false

func start_wave(wave_num: int) -> void:
	var game: Node = get_node("/root/Game")
	_wave            = wave_num
	_snails_to_spawn = game.snails_per_wave(wave_num)
	_spawn_interval  = game.spawn_interval_for_wave(wave_num)
	_spawn_timer     = 0.0
	_active_snails   = 0
	_spawning        = true

func _process(delta: float) -> void:
	if not _spawning:
		return
	_spawn_timer -= delta
	if _spawn_timer <= 0.0 and _snails_to_spawn > 0:
		_spawn_timer = _spawn_interval
		_spawn_snail()
	if _snails_to_spawn == 0 and _active_snails == 0:
		_spawning = false
		emit_signal("wave_ended")

func _spawn_snail() -> void:
	if snail_scene == null:
		return
	var game: Node  = get_node("/root/Game")
	var snail: Snail = snail_scene.instantiate() as Snail

	# ── Determine snail type ──────────────────────────────────────────────────
	if _wave >= 6:
		var r := randf()
		if   r < 0.30: snail.snail_type = Snail.SnailType.GOLDEN
		elif r < 0.70: snail.snail_type = Snail.SnailType.SILVER
		else:          snail.snail_type = Snail.SnailType.NORMAL
	elif _wave >= 4:
		var r := randf()
		if   r < 0.20: snail.snail_type = Snail.SnailType.GOLDEN
		elif r < 0.50: snail.snail_type = Snail.SnailType.SILVER
		else:          snail.snail_type = Snail.SnailType.NORMAL
	elif _wave >= 2:
		snail.snail_type = Snail.SnailType.SILVER if randf() < 0.30 else Snail.SnailType.NORMAL

	# ── Assign trait (wave 3+) ────────────────────────────────────────────────
	if _wave >= 3:
		var chance: float = 0.15 if _wave < 5 else 0.25
		var r := randf()
		if   r < chance:                                   snail.trait_type = Snail.Trait.ARMORED
		elif r < chance * 2.0:                             snail.trait_type = Snail.Trait.RUNNER
		elif r < chance * 3.0:                             snail.trait_type = Snail.Trait.SHELTERED
		elif _wave >= 4 and r < chance * 3.0 + 0.12:      snail.trait_type = Snail.Trait.WIZARD
		elif _wave >= 4 and r < chance * 3.0 + 0.24:      snail.trait_type = Snail.Trait.LEGGED
		elif _wave >= 5 and r < chance * 3.0 + 0.36:      snail.trait_type = Snail.Trait.COOL

	get_tree().current_scene.add_child(snail)
	snail.global_position = global_position
	snail.setup(game.path_points)
	_snails_to_spawn -= 1
	_active_snails   += 1

	snail.connect("died",            _on_snail_gone)
	snail.connect("reached_lettuce", _on_snail_gone)
	emit_signal("snail_spawned", snail)

func _on_snail_gone(_snail = null) -> void:
	_active_snails = max(0, _active_snails - 1)
