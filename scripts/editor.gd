extends Node2D
## Map editor. Mirrors original/src/editor.c startNewEditor / editorLoop.
##
## The editor has a 250x250 cell canvas, pieces are 40x40 road_mini tiles, and
## the view follows the cursor. Controls (same keys as the C editor):
##   Arrows - move the cursor by one piece; PgUp/PgDn - jump a screen
##   F2/F3 - cycle the current piece backward / forward
##   Space/Enter - place the current piece (replaces any piece on the cell)
##   D/Delete - remove the piece under the cursor
##   S - save the map (prompts for a name)
##   L - load a map (prompts for a name)
##   Esc - quit to the main menu
##
## The C editor only uses road_mini001..006 as thumbnails, so the editor only
## cycles pieces 0..5. Saved maps are written in the same "x y piece" format
## as the C editor, but the port also writes the .txt and _checkp files the
## race loader needs, so a saved map can actually be raced in Custom Maps
## (the C version only wrote those for piece 12, which can never be chosen).

const PIECE_SIZE := 40
const MAX_CELLS := 250
const MAX_PIECES := 6
const MAX_TILE_TYPES := 14

var _background: ColorRect = null
var _pieces_node: Node2D = null
var _cursor_rect: ColorRect = null
var _pieces: Array = []
var _current_piece := 0
var _cursor := Vector2i.ZERO
var _offset := Vector2i.ZERO
var _textures := []
var _saving := false
var _loading := false
var _prompt: LineEdit = null
var _prompt_label: Label = null
var _font: Font = null


func _ready() -> void:
	_font = load("res://assets/fonts/VeraBd.ttf") as Font
	for i in range(MAX_TILE_TYPES):
		var path := "res://assets/construct/road_mini%03d.png" % (i + 1)
		var tex := load(path) as Texture2D
		_textures.append(tex)
	_background = ColorRect.new()
	_background.color = Color(0.0, 121.0 / 255.0, 16.0 / 255.0, 1.0)
	_background.set_size(Vector2(640, 480))
	add_child(_background)
	var tiles := Node2D.new()
	add_child(tiles)
	_pieces_node = tiles
	_cursor_rect = ColorRect.new()
	_cursor_rect.color = Color(1.0, 1.0, 1.0, 0.0)
	_cursor_rect.set_size(Vector2(PIECE_SIZE, PIECE_SIZE))
	_cursor_rect.visible = false
	add_child(_cursor_rect)
	_prompt_label = Label.new()
	_prompt_label.add_theme_font_override("font", _font)
	_prompt_label.add_theme_font_size_override("font_size", 12)
	_prompt_label.position = Vector2(10, 10)
	_prompt_label.visible = false
	add_child(_prompt_label)
	_prompt = LineEdit.new()
	_prompt.add_theme_font_override("font", _font)
	_prompt.add_theme_font_size_override("font_size", 12)
	_prompt.set_size(Vector2(300, 20))
	_prompt.position = Vector2(10, 30)
	_prompt.visible = false
	_prompt.text_submitted.connect(_on_prompt_submitted)
	add_child(_prompt)
	_redraw()


func _placement_id(pos: Vector2i) -> Vector2i:
	return pos


func _redraw() -> void:
	for child in _pieces_node.get_children():
		child.queue_free()
	for piece in _pieces:
		var pos: Vector2i = piece["pos"]
		var tex: Texture2D = _textures[piece["piece"]]
		if tex == null:
			continue
		var spr := Sprite2D.new()
		spr.texture = tex
		spr.centered = false
		spr.position = Vector2(pos.x - _offset.x, pos.y - _offset.y)
		_pieces_node.add_child(spr)
	# current piece ghost
	var tex_current: Texture2D = _textures[_current_piece]
	if tex_current != null:
		var ghost := Sprite2D.new()
		ghost.texture = tex_current
		ghost.centered = false
		ghost.position = Vector2(_cursor.x - _offset.x, _cursor.y - _offset.y)
		_pieces_node.add_child(ghost)
	# cursor outline: a ColorRect border drawn with Line2D
	queue_redraw()


func _draw() -> void:
	var x := _cursor.x - _offset.x
	var y := _cursor.y - _offset.y
	draw_rect(Rect2(Vector2(x, y), Vector2(PIECE_SIZE, PIECE_SIZE)), Color.WHITE, false, 1.0)


func _normalize_position() -> void:
	if _cursor.x < 0:
		_cursor.x = 0
	if _cursor.y < 0:
		_cursor.y = 0
	if _cursor.x >= MAX_CELLS - PIECE_SIZE:
		_cursor.x = MAX_CELLS - PIECE_SIZE
	if _cursor.y >= MAX_CELLS - PIECE_SIZE:
		_cursor.y = MAX_CELLS - PIECE_SIZE
	if _cursor.x < _offset.x:
		_offset.x = _cursor.x
	if _cursor.y < _offset.y:
		_offset.y = _cursor.y
	if _offset.x < 0:
		_offset.x = 0
	if _offset.y < 0:
		_offset.y = 0


func _place_piece() -> void:
	for piece in _pieces:
		if piece["pos"] == _cursor:
			piece["piece"] = _current_piece
			_redraw()
			return
	_pieces.append({"pos": _cursor, "piece": _current_piece})
	_redraw()


func _remove_piece() -> void:
	for i in range(_pieces.size()):
		if _pieces[i]["pos"] == _cursor:
			_pieces.remove_at(i)
			break
	_redraw()


func _save_file(name: String) -> void:
	var path := "res://assets/maps/custom/%s" % name
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return
	for piece in _pieces:
		file.store_line("%d %d %d" % [piece["pos"].x, piece["pos"].y, piece["piece"]])
	file.close()
	# Write the start/checkpoint files the C editor wrote for piece 12, using
	# the first placed piece as the start, so the map can be raced:
	# (see editorSaveCheckp / editorSaveFile).
	if not _pieces.is_empty():
		var start := _pieces[0]["pos"] as Vector2i
		var cp := FileAccess.open("res://assets/maps/custom/%s_checkp" % name, FileAccess.WRITE)
		var sx := start.x * 5
		var sy := start.y * 5
		cp.store_line("%d %d %d %d" % [sx + 20, sy + 100, sx + 180, sy + 100])
		cp.store_line("%d %d %d %d" % [sx + 20, sy + 200, sx + 180, sy + 200])
		cp.close()
		var txt := FileAccess.open("res://assets/maps/custom/%s.txt" % name, FileAccess.WRITE)
		txt.store_line("map_name=%s" % name)
		txt.store_line("checkpts=16")
		txt.store_line("player1x=%d" % (sx + 70))
		txt.store_line("player1y=%d" % (sy + 45))
		txt.store_line("player1r=90")
		txt.store_line("player2x=%d" % (sx + 130))
		txt.store_line("player2y=%d" % (sy + 40))
		txt.store_line("player2r=90")
		txt.close()


func _load_file(name: String) -> void:
	var file := FileAccess.open("res://assets/maps/custom/%s" % name, FileAccess.READ)
	if file == null:
		return
	_pieces.clear()
	while not file.eof_reached():
		var line := file.get_line().strip_edges()
		if line == "":
			continue
		var parts := line.split(" ", false)
		if parts.size() == 3:
			_pieces.append({"pos": Vector2i(int(parts[0]), int(parts[1])), "piece": clamp(int(parts[2]), 0, MAX_TILE_TYPES - 1)})
	_redraw()


func _show_prompt(kind: String) -> void:
	_saving = kind == "save"
	_loading = kind == "load"
	_prompt_label.text = "Save as:" if _saving else "Load file:"
	_prompt_label.visible = true
	_prompt.visible = true
	_prompt.text = ""
	_prompt.grab_focus()


func _on_prompt_submitted(text: String) -> void:
	_prompt_label.visible = false
	_prompt.visible = false
	if _saving:
		_save_file(text)
	elif _loading:
		_load_file(text)
	_saving = false
	_loading = false


func _input(event: InputEvent) -> void:
	if _prompt.visible:
		return
	if not (event is InputEventKey):
		return
	var key := event as InputEventKey
	if not key.pressed or key.echo:
		return
	match key.keycode:
		KEY_PAGEUP:
			_cursor.y -= 480
			_normalize_position()
			_redraw()
		KEY_PAGEDOWN:
			_cursor.y += 480
			_normalize_position()
			_redraw()
		KEY_UP:
			_cursor.y -= PIECE_SIZE
			_normalize_position()
			_redraw()
		KEY_DOWN:
			_cursor.y += PIECE_SIZE
			_normalize_position()
			_redraw()
		KEY_LEFT:
			_cursor.x -= PIECE_SIZE
			_normalize_position()
			_redraw()
		KEY_RIGHT:
			_cursor.x += PIECE_SIZE
			_normalize_position()
			_redraw()
		KEY_F2:
			_current_piece = (_current_piece - 1) if _current_piece > 0 else MAX_PIECES - 1
			_redraw()
		KEY_F3:
			_current_piece = (_current_piece + 1) % MAX_PIECES
			_redraw()
		KEY_SPACE, KEY_ENTER, KEY_KP_ENTER:
			_place_piece()
		KEY_S:
			_show_prompt("save")
		KEY_L:
			_show_prompt("load")
		KEY_D, KEY_DELETE:
			_remove_piece()
		KEY_ESCAPE:
			get_tree().change_scene_to_file("res://scenes/menu.tscn")
