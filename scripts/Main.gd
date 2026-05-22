extends Node3D

enum PlacementMode { NONE, SALT_GUN, TRAP, EYE, TRAP_FACTORY, EYE_FACTORY, WARRIOR_FACTORY }

@export var salt_gun_scene:        PackedScene
@export var trap_scene:            PackedScene
@export var eye_scene:             PackedScene
@export var trap_factory_scene:    PackedScene
@export var eye_factory_scene:     PackedScene
@export var warrior_factory_scene: PackedScene

@onready var map_root:        Node3D         = $MapRoot
@onready var camera:          Camera3D       = $IsometricCamera
@onready var spawner:         Node3D         = $Spawner
@onready var placement_ghost: Node3D         = $PlacementGhost
@onready var ui_wave:         Label          = $UI/HUD/TopBar/WaveLabel
@onready var ui_gold:         Label          = $UI/HUD/TopBar/GoldLabel
@onready var ui_score:        Label          = $UI/HUD/TopBar/ScoreLabel
@onready var ui_hearts:       HBoxContainer  = $UI/HUD/TopBar/Hearts
@onready var ui_message:      Label          = $UI/HUD/MessageLabel
@onready var weapon_dropdown: OptionButton   = $UI/ToolBar/WeaponDropdown
@onready var weapon_desc:     Label          = $UI/ToolBar/WeaponDesc
@onready var countdown_label: Label          = $UI/ToolBar/CountdownLabel
@onready var btn_pause:       Button         = $UI/ToolBar/BtnPause
@onready var btn_home:        Button         = $UI/ToolBar/BtnHome
@onready var wave_overlay:    Control        = $UI/WaveOverlay
@onready var win_panel:       Control        = $UI/WinPanel
@onready var lose_panel:      Control        = $UI/LosePanel
@onready var joystick:        Control        = $UI/Joystick

# Camera panning (world units/s; 250 px/s @ 64 px = 2 world units)
const CAM_SPEED: float = 7.8125

const FOOTPRINTS: Dictionary = {
	1: [Vector2i(0, 0)],  # SALT_GUN  (1×1)
	2: [Vector2i(0, 0)],  # TRAP      (1×1)
	3: [Vector2i(0, 0)],  # EYE       (1×1)
	4: [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)],  # TRAP_FACTORY (2×2)
	5: [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)],  # EYE_FACTORY  (2×2)
	6: [Vector2i(0, 0), Vector2i(0, 1)],                                   # WARRIOR_FACTORY (1×2)
}
# SALT_GUN=1 on grass, TRAP=2 on path, rest on grass
const NEEDS_PATH: Dictionary        = { 1: false, 2: true,  3: false, 4: false, 5: false, 6: false }
const ADJACENT_TO_PATH: Dictionary  = { 1: false, 2: false, 3: false, 4: true,  5: false, 6: true  }
const COSTS:      Dictionary = { 1: 60,    2: 30,   3: 80,    4: 100,   5: 120,  6: 90    }
const WPN_NAMES  := [
	"Salt Gun", "Salt Trap", "Crying Eye",
	"Trap Factory", "Eye Factory", "Warrior Factory",
]
const WPN_ICONS  := ["🧂", "⛰️", "👁️", "🏭", "🏗️", "⚔️"]
const WPN_BADGES := ["∞",  "×5",  "15s", "5s",  "5s",  "5s"]
const WPN_DESCS  := [
	"🧂 Salt Gun — shoots salt at nearby snails.\nGrass tile only.  Cost: $60",
	"⛰️ Salt Trap — salt pile on the path.\nKills up to 5 snails. Runners immune.  Cost: $30",
	"👁️ Crying Eye — pursues & dissolves snails.\n15 sec lifespan. Sheltered immune.  Cost: $80",
	"🏭 Trap Factory — 2×2. Spawns a trap every 5 sec.\nGrass tile.  Cost: $100",
	"🏗️ Eye Factory — 2×2. Summons a crying eye every 5 sec.\nGrass tile.  Cost: $120",
	"⚔️ Warrior Factory — 1×2. Deploys a salt warrior every 5 sec.\nMust be beside path.  Cost: $90",
]

var placement_mode: PlacementMode = PlacementMode.NONE
var wave_in_progress: bool = false
var is_paused:        bool = false
var countdown_timer:  float = -1.0
const WAVE_COUNTDOWN: float = 3.0
var game_ref: Node
var _lettuce_node: Node3D = null

func _ready() -> void:
	game_ref = get_node("/root/Game")
	game_ref.reset()
	_setup_toolbar()
	_build_map()
	spawner.connect("wave_ended",    _on_wave_ended)
	spawner.connect("snail_spawned", _on_snail_spawned)
	game_ref.connect("game_over",    _on_game_over)
	btn_pause.pressed.connect(_toggle_pause)
	btn_home.pressed.connect(func():
		get_tree().change_scene_to_file("res://scenes/HomeScreen.tscn")
	)
	win_panel.get_node("VBox/BtnRestart").pressed.connect(_restart)
	win_panel.get_node("VBox/BtnMenu").pressed.connect(func():
		get_tree().change_scene_to_file("res://scenes/HomeScreen.tscn")
	)
	lose_panel.get_node("VBox/BtnRestart").pressed.connect(_restart)
	lose_panel.get_node("VBox/BtnMenu").pressed.connect(func():
		get_tree().change_scene_to_file("res://scenes/HomeScreen.tscn")
	)
	wave_overlay.visible  = false
	win_panel.visible     = false
	lose_panel.visible    = false
	countdown_label.text  = ""
	_update_hud()
	_begin_countdown()

func _restart() -> void:
	get_tree().paused = false
	get_tree().change_scene_to_file("res://scenes/Main.tscn")

func _begin_countdown() -> void:
	if game_ref.is_game_over or game_ref.is_game_won:
		return
	countdown_timer = WAVE_COUNTDOWN

func _process(delta: float) -> void:
	_update_hud()
	if placement_mode != PlacementMode.NONE:
		_update_ghost()
	_pan_camera(delta)
	if is_paused or wave_in_progress or game_ref.is_game_over or game_ref.is_game_won:
		return
	if countdown_timer < 0.0:
		return
	countdown_timer -= delta
	var secs: int = int(ceil(countdown_timer))
	countdown_label.text = "%d…" % secs if secs > 0 else ""
	if countdown_timer <= 0.0:
		countdown_timer = -1.0
		countdown_label.text = ""
		_start_wave()

func _toggle_pause() -> void:
	is_paused = not is_paused
	get_tree().paused = is_paused
	btn_pause.text = "▶ Resume" if is_paused else "⏸ Pause"

func _build_map() -> void:
	# ── Clear tile meshes only (weapons are children of Main, not map_root) ──
	for c in map_root.get_children():
		c.queue_free()

	# ── Generate map data once; reuse every subsequent wave ──
	if game_ref.map_tiles.is_empty():
		var data: Dictionary = MapGenerator.generate(game_ref.map_width, game_ref.map_height)
		game_ref.map_tiles = data["tiles"]
		game_ref.map_path  = data["path"]

	var tiles: Array = game_ref.map_tiles
	# Duplicate so clearing path_cells never mutates the stored map_path
	var path:  Array = game_ref.map_path.duplicate()

	# ── Rebuild path lookups (occupied_cells entries for weapons are kept) ──
	var keep: Dictionary = {}
	for cell in game_ref.occupied_cells:
		var v: String = game_ref.occupied_cells[cell]
		if v != "path" and v != "lettuce":
			keep[cell] = v
	game_ref.path_cells.clear()
	game_ref.path_points.clear()
	game_ref.occupied_cells.clear()
	for cell in keep:
		game_ref.occupied_cells[cell] = keep[cell]

	game_ref.path_cells = path
	for cell in path:
		game_ref.path_points.append(game_ref.grid_to_world(cell) + Vector3(0, 0.3, 0))
		game_ref.occupied_cells[cell] = "path"

	_place_lettuce(path[path.size() - 1])

	for z in range(game_ref.map_height):
		for x in range(game_ref.map_width):
			var ti: int = tiles[z][x]
			var tile := _make_tile(ti)
			tile.position = Vector3(x * game_ref.GRID, 0.0, z * game_ref.GRID)
			map_root.add_child(tile)

	spawner.global_position = game_ref.path_points[0]
	_center_camera()

func _make_tile(tile_type: int) -> Node3D:
	var root := Node3D.new()

	# ── Base slab ─────────────────────────────────────────────────────────────
	var mi  := MeshInstance3D.new()
	var bm  := BoxMesh.new()
	bm.size = Vector3(game_ref.GRID - 0.06, 0.20, game_ref.GRID - 0.06)
	mi.mesh = bm
	var base_mat := StandardMaterial3D.new()
	base_mat.roughness = 0.90
	match tile_type:
		MapGenerator.TileType.GRASS:
			base_mat.albedo_color = Color(0.22, 0.50, 0.15)
		MapGenerator.TileType.DIRT:
			base_mat.albedo_color = Color(0.55, 0.40, 0.25)
		MapGenerator.TileType.ROCK:
			base_mat.albedo_color = Color(0.42, 0.40, 0.38)
			base_mat.metallic     = 0.08
			base_mat.roughness    = 0.82
		MapGenerator.TileType.PATH:
			base_mat.albedo_color = Color(0.76, 0.56, 0.22)
			base_mat.emission_enabled = true
			base_mat.emission = Color(0.45, 0.28, 0.04)
			base_mat.emission_energy_multiplier = 0.18
	mi.material_override = base_mat
	root.add_child(mi)

	# ── Collision ─────────────────────────────────────────────────────────────
	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(game_ref.GRID, 0.3, game_ref.GRID)
	cs.shape = bs
	sb.add_child(cs)
	mi.add_child(sb)

	# ── Procedural surface details ─────────────────────────────────────────────
	match tile_type:
		MapGenerator.TileType.GRASS:
			_add_grass_blades(root)
		MapGenerator.TileType.DIRT:
			_add_dirt_pebbles(root)
		MapGenerator.TileType.ROCK:
			_add_rock_details(root)
		MapGenerator.TileType.PATH:
			_add_path_stones(root)
	return root

func _add_grass_blades(root: Node3D) -> void:
	var blade_mat := StandardMaterial3D.new()
	blade_mat.albedo_color = Color(0.30, 0.65, 0.18)
	blade_mat.roughness    = 0.80
	blade_mat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	# Spawn 7-11 grass blades per tile; each is a thin tapered box, tinted varied
	var count: int = randi_range(7, 11)
	var half: float = game_ref.GRID * 0.44
	for _i in count:
		var blade := MeshInstance3D.new()
		var bm2   := BoxMesh.new()
		var h: float  = randf_range(0.18, 0.36)
		bm2.size = Vector3(randf_range(0.04, 0.09), h, 0.03)
		blade.mesh = bm2
		var bm_mat := blade_mat.duplicate() as StandardMaterial3D
		var g: float = randf_range(0.50, 0.72)
		bm_mat.albedo_color = Color(0.16 + randf() * 0.16, g, 0.14 + randf() * 0.10)
		blade.material_override = bm_mat
		var px: float = randf_range(-half, half)
		var pz: float = randf_range(-half, half)
		blade.position = Vector3(px, 0.10 + h * 0.5, pz)
		blade.rotation_degrees.y = randf_range(0, 360)
		blade.rotation_degrees.z = randf_range(-18, 18)  # natural lean
		root.add_child(blade)
		# Animate wind: tween lean back and forth forever
		var tw := blade.create_tween().set_loops()
		var lean_a: float = randf_range(-22, -8)
		var lean_b: float = randf_range(8, 22)
		var spd:    float = randf_range(0.8, 1.6)
		tw.tween_property(blade, "rotation_degrees:z", lean_a, spd) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		tw.tween_property(blade, "rotation_degrees:z", lean_b, spd) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

func _add_dirt_pebbles(root: Node3D) -> void:
	var count: int  = randi_range(4, 7)
	var half: float = game_ref.GRID * 0.40
	for _i in count:
		var peb   := MeshInstance3D.new()
		var sm    := SphereMesh.new()
		var r: float = randf_range(0.045, 0.10)
		sm.radius = r
		sm.height = r * randf_range(0.7, 1.2)
		sm.radial_segments = 6
		sm.rings           = 4
		peb.mesh  = sm
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(
			randf_range(0.44, 0.62),
			randf_range(0.32, 0.46),
			randf_range(0.18, 0.30))
		mat.roughness = 0.92
		peb.material_override = mat
		peb.position = Vector3(
			randf_range(-half, half),
			0.10 + r * 0.5,
			randf_range(-half, half))
		peb.rotation_degrees = Vector3(randf()*30, randf()*360, randf()*30)
		root.add_child(peb)

func _add_rock_details(root: Node3D) -> void:
	# 2-4 angular boulder lumps on the rock tile
	var count: int  = randi_range(2, 4)
	var half: float = game_ref.GRID * 0.38
	for _i in count:
		var chunk  := MeshInstance3D.new()
		var bm3    := BoxMesh.new()
		bm3.size = Vector3(
			randf_range(0.22, 0.50),
			randf_range(0.10, 0.22),
			randf_range(0.18, 0.44))
		chunk.mesh = bm3
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(
			randf_range(0.34, 0.52),
			randf_range(0.32, 0.50),
			randf_range(0.30, 0.46))
		mat.roughness  = randf_range(0.70, 0.88)
		mat.metallic   = randf_range(0.05, 0.18)
		chunk.material_override = mat
		chunk.position = Vector3(
			randf_range(-half, half),
			0.10 + bm3.size.y * 0.5,
			randf_range(-half, half))
		chunk.rotation_degrees.y = randf_range(0, 360)
		chunk.rotation_degrees.x = randf_range(-15, 15)
		root.add_child(chunk)

func _add_path_stones(root: Node3D) -> void:
	# Scattered flat cobble squares along path tiles
	var count: int  = randi_range(3, 5)
	var half: float = game_ref.GRID * 0.40
	for _i in count:
		var stone  := MeshInstance3D.new()
		var bm4    := BoxMesh.new()
		bm4.size = Vector3(
			randf_range(0.18, 0.38),
			0.032,
			randf_range(0.14, 0.30))
		stone.mesh = bm4
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(
			randf_range(0.68, 0.82),
			randf_range(0.50, 0.64),
			randf_range(0.18, 0.28))
		mat.roughness = 0.80
		stone.material_override = mat
		stone.position = Vector3(
			randf_range(-half, half),
			0.102,
			randf_range(-half, half))
		stone.rotation_degrees.y = randf_range(0, 360)
		root.add_child(stone)

func _place_lettuce(cell: Vector2i) -> void:
	if is_instance_valid(_lettuce_node):
		_lettuce_node.queue_free()
	var ls: PackedScene = load("res://scenes/Lettuce.tscn")
	if ls == null:
		push_error("[Main] Failed to load res://scenes/Lettuce.tscn — check the scene for errors")
		return
	_lettuce_node = ls.instantiate()
	add_child(_lettuce_node)
	_lettuce_node.global_position = game_ref.grid_to_world(cell)
	_lettuce_node.connect("lettuce_destroyed", _on_lettuce_destroyed)
	game_ref.occupied_cells[cell] = "lettuce"

func _center_camera() -> void:
	var cx: float = (game_ref.map_width  - 1) * game_ref.GRID / 2.0
	var cz: float = (game_ref.map_height - 1) * game_ref.GRID / 2.0
	const H: float = 20.0
	camera.global_position = Vector3(cx + H, H, cz + H)

func _setup_toolbar() -> void:
	weapon_dropdown.clear()
	for i in range(WPN_NAMES.size()):
		weapon_dropdown.add_item("%s  %s   [%s]  $%d" % [
			WPN_ICONS[i], WPN_NAMES[i], WPN_BADGES[i], COSTS[i + 1]
		])
	weapon_dropdown.selected = -1
	weapon_dropdown.item_selected.connect(_on_weapon_selected)
	weapon_desc.text = "← pick a weapon"

func _on_weapon_selected(idx: int) -> void:
	placement_mode = (idx + 1) as PlacementMode
	weapon_desc.text = WPN_DESCS[idx]
	placement_ghost.visible = true
	_refresh_ghost_shape()

func _refresh_ghost_shape() -> void:
	for c in placement_ghost.get_children():
		c.queue_free()
	if placement_mode == PlacementMode.NONE:
		return
	for off in FOOTPRINTS[placement_mode]:
		var mi  := MeshInstance3D.new()
		var bm  := BoxMesh.new()
		bm.size = Vector3(game_ref.GRID - 0.1, 0.55, game_ref.GRID - 0.1)
		mi.mesh = bm
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.0, 1.0, 0.0, 0.42)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mi.material_override = mat
		mi.position = Vector3(off.x * game_ref.GRID, 0.28, off.y * game_ref.GRID)
		placement_ghost.add_child(mi)

func _pan_camera(delta: float) -> void:
	# Arrow keys / joystick: straight horizontal & vertical pan
	var dir: Vector2 = joystick.axis if joystick else Vector2.ZERO

	if Input.is_action_pressed("ui_left"):  dir.x -= 1.0
	if Input.is_action_pressed("ui_right"): dir.x += 1.0
	if Input.is_action_pressed("ui_up"):    dir.y -= 1.0
	if Input.is_action_pressed("ui_down"):  dir.y += 1.0
	if dir.length_squared() == 0.0:
		return
	dir = dir.normalized()

	# Straight axes: X arrow → world X, Y arrow → world Z
	var move: Vector3 = Vector3(dir.x, 0.0, dir.y) * CAM_SPEED * delta

	var map_cx: float = (game_ref.map_width  - 1) * game_ref.GRID / 2.0
	var map_cz: float = (game_ref.map_height - 1) * game_ref.GRID / 2.0
	var half_w: float = game_ref.map_width  * game_ref.GRID / 2.0
	var half_h: float = game_ref.map_height * game_ref.GRID / 2.0

	var new_pos: Vector3 = camera.global_position + move
	var h: float = camera.global_position.y
	new_pos.x = clamp(new_pos.x, map_cx + h - half_w - 2.0, map_cx + h + half_w + 2.0)
	new_pos.z = clamp(new_pos.z, map_cz + h - half_h - 2.0, map_cz + h + half_h + 2.0)
	camera.global_position = new_pos

func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_LEFT:
				if placement_mode != PlacementMode.NONE:
					_try_place()
			MOUSE_BUTTON_RIGHT:
				_cancel_placement()

func _ray_to_ground() -> Vector3:
	var mouse  := get_viewport().get_mouse_position()
	var origin := camera.project_ray_origin(mouse)
	var dir    := camera.project_ray_normal(mouse)
	if abs(dir.y) < 0.0001:
		return Vector3.ZERO
	var t := -origin.y / dir.y
	return origin + dir * t

func _world_to_cell(world: Vector3) -> Vector2i:
	return Vector2i(int(round(world.x / game_ref.GRID)), int(round(world.z / game_ref.GRID)))

func _update_ghost() -> void:
	var cell: Vector2i = _world_to_cell(_ray_to_ground())
	placement_ghost.global_position = Vector3(cell.x * game_ref.GRID, 0.0, cell.y * game_ref.GRID)
	var valid: bool = _placement_valid(cell)
	for child in placement_ghost.get_children():
		if child is MeshInstance3D:
			var mat := (child as MeshInstance3D).material_override as StandardMaterial3D
			if mat:
				mat.albedo_color = Color(0.0, 1.0, 0.0, 0.42) if valid else Color(1.0, 0.0, 0.0, 0.42)

func _placement_valid(base_cell: Vector2i) -> bool:
	if placement_mode == PlacementMode.NONE:
		return false
	var needs_path: bool = NEEDS_PATH[placement_mode]
	var needs_adj:  bool = ADJACENT_TO_PATH[placement_mode]
	for off in FOOTPRINTS[placement_mode]:
		var cell: Vector2i = base_cell + off
		if cell.x < 0 or cell.x >= game_ref.map_width or cell.y < 0 or cell.y >= game_ref.map_height:
			return false
		if needs_path:
			if game_ref.occupied_cells.get(cell, "") != "path":
				return false
		else:
			if game_ref.occupied_cells.has(cell):
				return false
	if needs_adj:
		var has_adj_path := false
		for off in FOOTPRINTS[placement_mode]:
			var cell: Vector2i = base_cell + off
			for nb in [Vector2i(1,0), Vector2i(-1,0), Vector2i(0,1), Vector2i(0,-1)]:
				if game_ref.occupied_cells.get(cell + nb, "") == "path":
					has_adj_path = true
					break
			if has_adj_path:
				break
		if not has_adj_path:
			return false
	return true

func _try_place() -> void:
	var base_cell: Vector2i = _world_to_cell(_ray_to_ground())
	if not _placement_valid(base_cell):
		_show_msg("Cannot place here!")
		return
	if not game_ref.spend_gold(COSTS[placement_mode]):
		_show_msg("Not enough gold!")
		return
	_do_place(base_cell)
	# Keep mode + ghost active so the player can place more of the same item

func _do_place(base_cell: Vector2i) -> void:
	var scene: PackedScene
	match placement_mode:
		PlacementMode.SALT_GUN:         scene = salt_gun_scene
		PlacementMode.TRAP:             scene = trap_scene
		PlacementMode.EYE:              scene = eye_scene
		PlacementMode.TRAP_FACTORY:     scene = trap_factory_scene
		PlacementMode.EYE_FACTORY:      scene = eye_factory_scene
		PlacementMode.WARRIOR_FACTORY:  scene = warrior_factory_scene
	if scene == null:
		return
	var weapon: Node3D = scene.instantiate()
	add_child(weapon)
	weapon.global_position = game_ref.grid_to_world(base_cell) + Vector3(0, 0.01, 0)
	var needs_path: bool = NEEDS_PATH[placement_mode]
	for off in FOOTPRINTS[placement_mode]:
		var cell: Vector2i = base_cell + off
		game_ref.occupied_cells[cell] = "trap" if needs_path else "weapon"
	if weapon.has_method("setup"):
		weapon.setup(base_cell)

func _cancel_placement() -> void:
	placement_mode = PlacementMode.NONE
	placement_ghost.visible = false
	weapon_dropdown.selected = -1
	weapon_desc.text = "Select a weapon to place"

func _start_wave() -> void:
	if wave_in_progress or game_ref.is_game_over or game_ref.is_game_won:
		return
	game_ref.wave += 1
	wave_in_progress = true
	_play_wave_anim(game_ref.wave)

func _play_wave_anim(wave_num: int) -> void:
	wave_overlay.visible = true
	var vp  := get_viewport().get_visible_rect().size
	var cx  := vp.x * 0.5
	var cy  := vp.y * 0.5

	var wr:  ColorRect = wave_overlay.get_node("WipeRect")
	var bl:  ColorRect = wave_overlay.get_node("BannerLeft")
	var br:  ColorRect = wave_overlay.get_node("BannerRight")
	var fl:  ColorRect = wave_overlay.get_node("Flash")
	var sl:  Label     = wave_overlay.get_node("SubLabel")
	var wl:  Label     = wave_overlay.get_node("WaveLabel")
	var ftl: Label     = wave_overlay.get_node("FightLabel")

	# ── pick a random style each wave ──────────────────────────────────────────
	# 0 = panels from sides  1 = panels from top/bottom  2 = diagonal wipe
	var style: int = randi() % 3

	# ── random accent colour pair for banners ──────────────────────────────────
	var palettes := [
		[Color(0.70, 0.04, 0.04, 0.95), Color(0.04, 0.07, 0.58, 0.95)],  # red / blue
		[Color(0.10, 0.38, 0.08, 0.95), Color(0.50, 0.06, 0.44, 0.95)],  # green / purple
		[Color(0.55, 0.35, 0.00, 0.95), Color(0.02, 0.28, 0.48, 0.95)],  # amber / teal
		[Color(0.12, 0.12, 0.12, 0.96), Color(0.42, 0.42, 0.42, 0.95)],  # dark / grey
	]
	var pal: Array = palettes[randi() % palettes.size()]
	bl.color = pal[0]
	br.color = pal[1]

	# ── sizes ──────────────────────────────────────────────────────────────────
	wr.size  = vp
	fl.size  = vp
	sl.size  = Vector2(320.0, 58.0)
	wl.size  = Vector2(320.0, 155.0)
	ftl.size = Vector2(480.0, 120.0)

	# ── pivot centres ──────────────────────────────────────────────────────────
	sl.pivot_offset  = Vector2(160.0, 29.0)
	wl.pivot_offset  = Vector2(160.0, 77.0)
	ftl.pivot_offset = Vector2(240.0, 60.0)

	wl.text        = "%d" % wave_num
	fl.modulate.a  = 0.0
	wr.modulate.a  = 1.0
	wr.position    = Vector2.ZERO
	sl.modulate.a  = 0.0;  sl.scale  = Vector2(2.2, 2.2)
	wl.modulate.a  = 0.0;  wl.scale  = Vector2(2.2, 2.2)
	ftl.modulate.a = 0.0;  ftl.scale = Vector2(1.0, 1.0)
	sl.position    = Vector2(cx - 160.0, cy - 160.0)
	wl.position    = Vector2(cx - 160.0, cy - 95.0)

	# ── style-specific banner setup ────────────────────────────────────────────
	match style:
		0:  # sides
			bl.size = Vector2(cx, vp.y);  br.size = Vector2(cx, vp.y)
			bl.position = Vector2(-cx, 0);  br.position = Vector2(vp.x, 0)
			ftl.position = Vector2(cx - 240.0, -145.0)
		1:  # top / bottom
			bl.size = Vector2(vp.x, cy);  br.size = Vector2(vp.x, cy)
			bl.position = Vector2(0, -cy);  br.position = Vector2(0, vp.y)
			ftl.position = Vector2(cx - 240.0, vp.y + 20.0)
		2:  # diagonal (left half slides from bottom-left, right half from top-right)
			bl.size = Vector2(cx, vp.y);  br.size = Vector2(cx, vp.y)
			bl.position = Vector2(-cx, vp.y * 0.4)
			br.position = Vector2(vp.x, -vp.y * 0.4)
			ftl.position = Vector2(cx - 240.0, -145.0)

	var tw := create_tween()

	# ── Phase 1: single soft dissolve off the black wipe (no rapid flashes) ───
	tw.tween_property(wr, "modulate:a", 0.0, 0.35).set_trans(Tween.TRANS_SINE)

	# ── Phase 2: banners sweep in ──────────────────────────────────────────────
	match style:
		0:
			tw.tween_property(bl, "position:x", 0.0, 0.22) \
				.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			tw.parallel().tween_property(br, "position:x", cx, 0.22) \
				.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		1:
			tw.tween_property(bl, "position:y", 0.0, 0.22) \
				.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			tw.parallel().tween_property(br, "position:y", cy, 0.22) \
				.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		2:
			tw.tween_property(bl, "position", Vector2(0.0, 0.0), 0.24) \
				.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			tw.parallel().tween_property(br, "position", Vector2(cx, 0.0), 0.24) \
				.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	# gentle glow on collision (much softer than before)
	tw.tween_property(fl, "modulate:a", 0.28, 0.12).set_trans(Tween.TRANS_SINE)
	tw.tween_property(fl, "modulate:a", 0.0,  0.28).set_trans(Tween.TRANS_SINE)

	# ── Phase 3: "WAVE" sub-label + number settle in ───────────────────────────
	tw.tween_property(sl, "modulate:a", 1.0, 0.12)
	tw.parallel().tween_property(wl, "modulate:a", 1.0, 0.12)
	tw.tween_property(sl, "scale", Vector2(1.0, 1.0), 0.30) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(wl, "scale", Vector2(1.0, 1.0), 0.30) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	# ── Phase 4: "FIGHT!" drops / rises in from random edge ───────────────────
	tw.tween_property(ftl, "modulate:a", 1.0, 0.12)
	match style:
		0, 2:  # from above
			tw.tween_property(ftl, "position:y", cy - 60.0, 0.22) \
				.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		1:  # from below
			tw.tween_property(ftl, "position:y", cy - 60.0, 0.22) \
				.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	# slight pulse instead of a flash
	tw.tween_property(ftl, "scale", Vector2(1.10, 1.10), 0.08)
	tw.tween_property(ftl, "scale", Vector2(1.0,  1.0),  0.12).set_trans(Tween.TRANS_SINE)

	# ── Hold ──────────────────────────────────────────────────────────────────
	tw.tween_interval(0.70)

	# ── Phase 5: "FIGHT!" fades + scales out ──────────────────────────────────
	tw.tween_property(ftl, "scale",     Vector2(1.40, 1.40), 0.26).set_trans(Tween.TRANS_QUAD)
	tw.parallel().tween_property(ftl, "modulate:a", 0.0, 0.26)

	# ── Phase 6: banners slide away, labels fade ──────────────────────────────
	match style:
		0:
			tw.tween_property(bl, "position:x", -cx,   0.24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			tw.parallel().tween_property(br, "position:x", vp.x, 0.24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		1:
			tw.tween_property(bl, "position:y", -cy,   0.24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			tw.parallel().tween_property(br, "position:y", vp.y, 0.24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		2:
			tw.tween_property(bl, "position", Vector2(-cx, vp.y * 0.4),  0.24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			tw.parallel().tween_property(br, "position", Vector2(vp.x, -vp.y * 0.4), 0.24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(wl,  "modulate:a", 0.0, 0.22)
	tw.parallel().tween_property(sl,  "modulate:a", 0.0, 0.22)

	# ── Phase 7: smooth black wipe back over, then dissolve ───────────────────
	tw.tween_property(wr, "modulate:a", 1.0, 0.22).set_trans(Tween.TRANS_SINE)
	tw.tween_property(wr, "modulate:a", 0.0, 0.28).set_trans(Tween.TRANS_SINE)

	tw.tween_callback(func():
		wave_overlay.visible = false
		spawner.start_wave(wave_num)
	)

func _on_wave_ended() -> void:
	wave_in_progress = false
	game_ref.add_score(50)
	game_ref.add_gold(50 + game_ref.wave * 10)
	game_ref.restore_lettuce_hp()
	_show_msg("Wave %d done! +50pts +gold +1hp" % game_ref.wave)
	_grow_map()
	_begin_countdown()

func _grow_map() -> void:
	if randf() < 0.5:
		game_ref.map_width  += 1
	else:
		game_ref.map_height += 1
	# Extend stored map data for the new column/row only
	if not game_ref.map_tiles.is_empty():
		MapGenerator.extend_map(game_ref.map_tiles, game_ref.map_path,
				game_ref.map_width, game_ref.map_height)
	for s in get_tree().get_nodes_in_group("snails"):
		if is_instance_valid(s):
			s.queue_free()
	_build_map()

func _on_snail_spawned(snail: Node3D) -> void:
	snail.connect("died",            _on_snail_died)
	snail.connect("reached_lettuce", _on_snail_reached)

func _on_snail_died(snail) -> void:
	game_ref.add_score(snail.score_reward)
	game_ref.add_gold(snail.gold_reward)

func _on_snail_reached(_snail: Node3D) -> void:
	game_ref.lose_lettuce_hp()
	_show_msg("A snail reached the lettuce! %d hp left" % game_ref.lettuce_hp)

func _on_lettuce_destroyed() -> void:
	_on_game_over()

func _on_game_over() -> void:
	if lose_panel.visible:
		return
	lose_panel.visible = true
	(lose_panel.get_node("VBox/ScoreLabel") as Label).text = "Score: %d" % game_ref.score
	countdown_timer = -1.0
	countdown_label.text = ""
	btn_pause.disabled = true

func _show_win() -> void:
	game_ref.is_game_won = true
	win_panel.visible = true
	(win_panel.get_node("VBox/ScoreLabel") as Label).text = "Score: %d" % game_ref.score

func _update_hud() -> void:
	if not is_node_ready():
		return
	ui_wave.text  = "Wave %d" % game_ref.wave
	ui_score.text = "Score: %d" % game_ref.score
	ui_gold.text  = "💰 %d" % game_ref.gold
	for i in range(ui_hearts.get_child_count()):
		(ui_hearts.get_child(i) as Label).modulate = (
			Color(1.0, 0.15, 0.15) if i < game_ref.lettuce_hp else Color(0.3, 0.3, 0.3)
		)

func _show_msg(msg: String) -> void:
	ui_message.text = msg
