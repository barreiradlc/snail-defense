class_name MapGenerator
extends Node

enum TileType { GRASS, DIRT, WATER, PATH }

static func generate(width: int, height: int) -> Dictionary:
	var tiles: Array = []
	for z in range(height):
		var row: Array = []
		for x in range(width):
			var r := randf()
			if r < 0.55:
				row.append(TileType.GRASS)
			elif r < 0.80:
				row.append(TileType.DIRT)
			else:
				row.append(TileType.WATER)
		tiles.append(row)

	var path := _generate_path(width, height)
	for cell in path:
		tiles[cell.y][cell.x] = TileType.PATH

	return {"tiles": tiles, "path": path}

static func _generate_path(width: int, height: int) -> Array:
	var path: Array = []
	var cur_row := height / 2
	path.append(Vector2i(0, cur_row))
	for col in range(1, width):
		var dev := randi_range(-1, 1)
		cur_row = clamp(cur_row + dev, 1, height - 2)
		path.append(Vector2i(col, cur_row))
	return path

# Extends existing tiles/path in-place when the map grows by one column or row.
# Pass the NEW target dimensions; tiles/path are mutated directly.
static func extend_map(tiles: Array, path: Array, new_width: int, new_height: int) -> void:
	var old_width:  int = tiles[0].size() if tiles.size() > 0 else 0
	var old_height: int = tiles.size()

	# ── Grow wider: add a new column of random tiles + one more path step ──
	if old_width < new_width:
		for row in tiles:
			var r := randf()
			if r < 0.55:
				row.append(TileType.GRASS)
			elif r < 0.80:
				row.append(TileType.DIRT)
			else:
				row.append(TileType.WATER)
		# Extend path by one step into the new column
		var last: Vector2i = path[path.size() - 1]
		var next_row: int  = clamp(last.y + randi_range(-1, 1), 1, new_height - 2)
		var next_cell      := Vector2i(new_width - 1, next_row)
		path.append(next_cell)
		tiles[next_row][new_width - 1] = TileType.PATH

	# ── Grow taller: append a new row of random tiles (path unchanged) ──
	if old_height < new_height:
		var new_row: Array = []
		for _x in range(new_width):
			var r := randf()
			if r < 0.55:
				new_row.append(TileType.GRASS)
			elif r < 0.80:
				new_row.append(TileType.DIRT)
			else:
				new_row.append(TileType.WATER)
		tiles.append(new_row)
