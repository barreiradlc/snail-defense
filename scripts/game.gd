extends Node

signal game_over
signal game_won

var map_width: int = 6
var map_height: int = 6
const GRID: float = 2.0

var gold: int = 150
var lettuce_hp: int = 5
var lettuce_max_hp: int = 5
var wave: int = 0
var score: int = 0
var is_game_over: bool = false
var is_game_won: bool = false

var path_cells: Array = []
var path_points: Array = []
var occupied_cells: Dictionary = {}

# Persistent map data — generated once, reused every wave
var map_tiles: Array = []   # Array[Array[int]] — rows of MapGenerator.TileType
var map_path:  Array = []   # Array[Vector2i]

var salt_gun_cost    := 60
var trap_cost        := 30
var eye_cost         := 80
var trap_factory_cost  := 120
var eye_factory_cost   := 150
var warrior_factory_cost := 100

var music_volume: float = 1.0
var sfx_volume:   float = 1.0
const SAVE_PATH := "user://settings.cfg"

func _ready() -> void:
	_load_settings()

func snails_per_wave(w: int) -> int:
	return 5 + (w - 1) * 3

func spawn_interval_for_wave(w: int) -> float:
	return max(0.8, 3.0 - (w - 1) * 0.3)

func add_gold(amount: int) -> void:
	gold += amount

func spend_gold(amount: int) -> bool:
	if gold >= amount:
		gold -= amount
		return true
	return false

func lose_lettuce_hp() -> void:
	lettuce_hp -= 1
	if lettuce_hp <= 0:
		lettuce_hp = 0
		is_game_over = true
		emit_signal("game_over")

func restore_lettuce_hp() -> void:
	lettuce_hp = min(lettuce_hp + 1, lettuce_max_hp)

func add_score(amount: int) -> void:
	score += amount

func reset() -> void:
	map_width = 6
	map_height = 6
	gold = 150
	lettuce_hp = 5
	wave = 0
	score = 0
	is_game_over = false
	is_game_won = false
	path_cells.clear()
	path_points.clear()
	occupied_cells.clear()

func is_path_cell(cell: Vector2i) -> bool:
	var v: String = occupied_cells.get(cell, "")
	return v == "path" or v == "trap"

func is_cell_free(cell: Vector2i) -> bool:
	return not occupied_cells.has(cell)

func occupy_cell(cell: Vector2i, type: String) -> void:
	occupied_cells[cell] = type

func free_cell(cell: Vector2i) -> void:
	occupied_cells.erase(cell)

func grid_to_world(cell: Vector2i) -> Vector3:
	return Vector3(cell.x * GRID, 0.0, cell.y * GRID)

func world_to_grid(world: Vector3) -> Vector2i:
	return Vector2i(int(round(world.x / GRID)), int(round(world.z / GRID)))

func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "music_volume", music_volume)
	cfg.set_value("audio", "sfx_volume", sfx_volume)
	cfg.save(SAVE_PATH)

func _load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK:
		music_volume = cfg.get_value("audio", "music_volume", 1.0)
		sfx_volume   = cfg.get_value("audio", "sfx_volume",   1.0)
