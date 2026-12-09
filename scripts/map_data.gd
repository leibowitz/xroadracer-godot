class_name MapData
extends RefCounted
## Map loading, mirroring original/src/read.c, mapdesigned.c and custom.c.
##
## Static maps read the same files as the C original:
##   maps/static/<name>.png           - background (display)
##   maps/static/<name>_checkp.png    - checkpoint stripes, grey 0,8,16,... / 248 background
##   maps/static/<name>_road.png      - white road / black off-road, used by the AI
##   maps/static/<name>_collision.png - optional; non-white pixels are solid obstacles
##   maps/static/<name>.txt           - start positions, checkpoint count, lap records
## Custom maps are built from the tile file, as in custom.c:
##   maps/custom/<name>               - "x y piece" tile lines
##   maps/custom/<name>_checkp        - "x1 y1 x2 y2" checkpoint line segments
##   maps/custom/<name>.txt           - same text format as the static maps

const MAP_TYPE_STATIC := 0
const MAP_TYPE_CUSTOM := 1

const STATIC_DIR := "res://assets/maps/static/"
const CUSTOM_DIR := "res://assets/maps/custom/"
const TILE_DIR := "res://assets/construct/"

var map_id: String = ""
var map_name: String = ""
var total_checkpoints: int = 0
var best_lap_time: int = 0
var gold_lap_time: int = 0
var max_tours: int = 10
var players_finished: int = 0
var time_elapsed: int = 0

var width: int = 0
var height: int = 0
var background_texture: Texture2D
var background_image: Image
var checkpoint_bytes := PackedByteArray()
var checkpoint_size := Vector2i.ZERO
var road_bytes := PackedByteArray()
var road_size := Vector2i.ZERO
var collision_bytes := PackedByteArray()
var collision_size := Vector2i.ZERO
var start_cars: Array = []


static func _load_image(path: String) -> Image:
	# Use the resource loader (not Image.load_from_file), which works in
	# editor and in an exported .pck. Texture images are imported lossless
	# (compress/mode=0 in the .import files), so the pixels are exact.
	# Check existence first so optional pictures (like *_collision.png,
	# which only a few maps have) do not print a loader error.
	if not FileAccess.file_exists(path):
		return null
	var tex := load(path) as Texture2D
	if tex == null:
		return null
	var img: Image = tex.get_image()
	if img.is_empty():
		return null
	return img


## Convert an image to a byte array of greyscale luminance.
## The checkpoint/road/collision pictures are greyscale in the C original, so
## this is exact for them (white = 255, black = 0, checkpoint stripes = 0,8,16..).
static func _l8_bytes(img: Image) -> PackedByteArray:
	if img == null:
		return PackedByteArray()
	var copy := Image.new()
	copy.copy_from(img)
	copy.convert(Image.FORMAT_L8)
	return copy.get_data()


static func _parse_txt(path: String) -> MapData:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return null
	var data := MapData.new()
	var player_number := 0
	while not file.eof_reached():
		var line := file.get_line().strip_edges()
		if line.length() < 10:
			continue
		if line.begins_with("map_name="):
			data.map_name = line.substr(9)
		elif line.begins_with("checkpts="):
			data.total_checkpoints = int(line.substr(9))
		elif line.begins_with("best_lap="):
			data.best_lap_time = int(line.substr(9))
		elif line.begins_with("gold_lap="):
			data.gold_lap_time = int(line.substr(9))
		elif line.begins_with("player"):
			var n_str := line.substr(6, 1)
			var n := int(n_str)
			var one: Dictionary
			if player_number == 0 or player_number < n:
				player_number = n
				one = {"x": 0.0, "y": 0.0, "rotation": 0.0}
				data.start_cars.append(one)
			elif data.start_cars.size() > 0:
				one = data.start_cars[data.start_cars.size() - 1]
			else:
				continue
			if line.substr(7, 2) == "x=":
				one["x"] = float(line.substr(9))
			elif line.substr(7, 2) == "y=":
				one["y"] = float(line.substr(9))
			elif line.substr(7, 2) == "r=":
				one["rotation"] = float(line.substr(9))
	return data


static func _draw_thick_line(img: Image, x1: float, y1: float, x2: float, y2: float, gray: int) -> void:
	# Mirror of primitive.c drawLineAB: a 10x10 square stamped along the line
	# at 1 pixel steps, stopping when both ends are within 10 pixels.
	var colour := Color(float(gray) / 255.0, float(gray) / 255.0, float(gray) / 255.0, 1.0)
	var ang := atan2(y2 - y1, x2 - x1)
	var cx := x1
	var cy := y1
	while absf(cx - x2) > 10.0 or absf(cy - y2) > 10.0:
		cx += cos(ang)
		cy += sin(ang)
		img.fill_rect(Rect2i(int(cx) - 5, int(cy) - 5, 10, 10), colour)


static func _load_static(id: String) -> MapData:
	var data := _parse_txt(STATIC_DIR + id + ".txt")
	if data == null:
		return null
	data.map_id = id
	var bg := _load_image(STATIC_DIR + id + ".png")
	if bg == null:
		return null
	var cp := _load_image(STATIC_DIR + id + "_checkp.png")
	if cp == null:
		return null
	data.width = bg.get_width()
	data.height = bg.get_height()
	data.background_image = bg
	data.background_texture = ImageTexture.create_from_image(bg)
	data.checkpoint_size = Vector2i(cp.get_width(), cp.get_height())
	data.checkpoint_bytes = _l8_bytes(cp)
	var road := _load_image(STATIC_DIR + id + "_road.png")
	if road != null:
		data.road_size = Vector2i(road.get_width(), road.get_height())
		data.road_bytes = _l8_bytes(road)
	var col := _load_image(STATIC_DIR + id + "_collision.png")
	if col != null:
		# Collision map: white is the passable corridor, everything else is a
		# solid obstacle (SDL colorkey white). Store 1 for solid, 0 for passable.
		var l8 := _l8_bytes(col)
		data.collision_size = Vector2i(col.get_width(), col.get_height())
		data.collision_bytes = PackedByteArray()
		data.collision_bytes.resize(l8.size())
		for i in range(l8.size()):
			# Values close to white are passable; keep a small tolerance for
			# anti-aliased noise (252) that the C colorkey would have counted.
			data.collision_bytes[i] = 1 if l8[i] < 250 else 0
	return data


static func _tile_path(piece: int) -> String:
	return TILE_DIR + "road_%03d.png" % (piece + 1)


static func _is_road_pixel(r: int, g: int, b: int) -> bool:
	# Grey road tiles are near-equal in all channels; the grass tiles
	# (0,121,16) have green far above red/blue, and the red/white kerbs
	# are far from grey too. Used to build an AI road mask for custom maps,
	# which the C original did not have (its AI stayed still on them).
	return abs(r - g) <= 20 and abs(g - b) <= 20 and abs(r - b) <= 20 and r > 100


static func _build_road_mask(bg: Image) -> PackedByteArray:
	var rgb := Image.new()
	rgb.copy_from(bg)
	rgb.convert(Image.FORMAT_RGB8)
	var data := rgb.get_data()
	var w := bg.get_width()
	var h := bg.get_height()
	var mask := PackedByteArray()
	mask.resize(w * h)
	var idx := 0
	for y in range(h):
		var row := y * w * 3
		for x in range(w):
			var off := row + x * 3
			var r := data[off]
			var g := data[off + 1]
			var b := data[off + 2]
			mask[idx] = 255 if _is_road_pixel(r, g, b) else 0
			idx += 1
	return mask


static func _load_custom(id: String) -> MapData:
	var data := _parse_txt(CUSTOM_DIR + id + ".txt")
	if data == null:
		return null
	data.map_id = id
	var size := 1250
	var green := Color(0.0, 121.0 / 255.0, 16.0 / 255.0, 1.0)
	var bg := Image.create(size, size, false, Image.FORMAT_RGB8)
	bg.fill(green)
	var file := FileAccess.open(CUSTOM_DIR + id, FileAccess.READ)
	if file == null:
		return null
	var tile_textures := {}
	while not file.eof_reached():
		var line := file.get_line().strip_edges()
		if line == "":
			continue
		var parts := line.split(" ", false)
		if parts.size() != 3:
			continue
		var px := int(parts[0])
		var py := int(parts[1])
		var piece := int(parts[2])
		if piece < 0 or piece > 13:
			continue
		if not tile_textures.has(piece):
			tile_textures[piece] = _load_image(_tile_path(piece))
		var tile: Image = tile_textures[piece]
		if tile == null:
			continue
		bg.blend_rect(tile, Rect2i(0, 0, tile.get_width(), tile.get_height()), Vector2i(px * 5, py * 5))
	data.width = size
	data.height = size
	data.background_image = bg
	data.background_texture = ImageTexture.create_from_image(bg)
	# Checkpoint image: 1250x1250 filled 248, then the _checkp segments drawn
	# thick, with grey steps 0,8,16 ... as in custom.c customLoadCheckp.
	var cp := Image.create(size, size, false, Image.FORMAT_L8)
	cp.fill(Color(248.0 / 255.0, 248.0 / 255.0, 248.0 / 255.0, 1.0))
	if not FileAccess.file_exists(CUSTOM_DIR + id + "_checkp"):
		# The C custom loader fails when the checkpoint file is missing,
		# so a map without it (map2, map3, jungle) cannot be raced.
		return null
	var cp_file := FileAccess.open(CUSTOM_DIR + id + "_checkp", FileAccess.READ)
	if cp_file != null:
		var bcl := 0
		while not cp_file.eof_reached():
			var line := cp_file.get_line().strip_edges()
			if line == "":
				continue
			var parts := line.split(" ", false)
			if parts.size() != 4:
				continue
			_draw_thick_line(cp, float(parts[0]), float(parts[1]), float(parts[2]), float(parts[3]), bcl * 8)
			bcl += 1
	data.checkpoint_size = Vector2i(size, size)
	data.checkpoint_bytes = cp.get_data()
	# Custom maps have no road/collision picture. Derive a road mask from the
	# composited tiles so the AI can drive (see _is_road_pixel).
	data.road_size = Vector2i(size, size)
	data.road_bytes = _build_road_mask(bg)
	return data


static func load_map(map_id: String, kind: int) -> MapData:
	if kind == MAP_TYPE_CUSTOM:
		return _load_custom(map_id)
	return _load_static(map_id)


static func list_static_maps() -> PackedStringArray:
	# The maps the original single-player menu offered (menu.c menuShow_Single).
	return PackedStringArray(["map1", "heightfing", "longroad", "softloop", "speedway", "waychoice", "pro1", "road1", "urban1"])


static func list_custom_maps() -> PackedStringArray:
	# Mirror the C custom menu: every file in the custom directory that has
	# no extension (the map data files), including maps that will fail to
	# load because their .txt/_checkp are missing (jungle, map2, map3).
	var result := PackedStringArray()
	var dir := DirAccess.open(CUSTOM_DIR)
	if dir == null:
		return result
	dir.list_dir_begin()
	while true:
		var name := dir.get_next()
		if name == "":
			break
		if name.contains("."):
			continue
		if name.ends_with("_checkp"):
			continue
		result.append(name)
	dir.list_dir_end()
	result.sort()
	return result
