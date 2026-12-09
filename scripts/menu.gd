extends Control
## Main menu. Mirrors load.c loadGameMenu + menu.c menuShow_Principal /
## menuShow_Single (menuKeyLoop with the bouton-3 selector and a stack of
## vertically centred menu items at menuTop 50, selector spacing 42).
##
## Principal menu: "Single Player", "Custom Maps", "Quit"
##   The C principal only showed Single Player and Quit; Custom Maps is an
##   explicit addition (see README) so the editor's maps are reachable.
## Single-player menu: the nine static maps the C menu listed, then Back.

const TOP_START := 50.0
const ITEM_STEP := 42.0  # selector height 27 + menu space 15

var _font: Font = null
var _items: Array = []
var _mode := "principal"  # principal, single, custom
var _selection := 0
var _selector: TextureRect = null
var _item_labels: Array = []
var _background: TextureRect = null
var _error_label: Label = null
var _error_ms := 0.0


func _ready() -> void:
	_font = load("res://assets/fonts/VeraBd.ttf") as Font
	_background = TextureRect.new()
	_background.texture = load("res://assets/images/menu_background_color.png") as Texture2D
	_background.set_size(Vector2(640, 480))
	add_child(_background)
	_selector = TextureRect.new()
	_selector.texture = load("res://assets/images/bouton-3.png") as Texture2D
	_selector.modulate = Color(1, 1, 1, 210.0 / 255.0)
	_selector.set_size(Vector2(105, 27))
	add_child(_selector)
	_error_label = Label.new()
	_error_label.add_theme_font_override("font", _font)
	_error_label.add_theme_font_size_override("font_size", 12)
	_error_label.add_theme_color_override("font_color", Color.YELLOW)
	_error_label.position = Vector2(10, 450)
	_error_label.hide()
	add_child(_error_label)
	_set_items(["Single Player", "Custom Maps", "Quit"], "principal")


func _item_rect(i: int) -> Rect2:
	var w := 105.0
	var h := 27.0
	var x := (640.0 - w) / 2.0
	var y := TOP_START + ITEM_STEP * i
	return Rect2(x, y, w, h)


func _to_array(items) -> Array:
	var arr := []
	for s in items:
		arr.append(str(s))
	return arr


func _set_items(items, mode: String) -> void:
	_items = _to_array(items)
	_mode = mode
	_selection = 0
	for label in _item_labels:
		label.queue_free()
	_item_labels.clear()
	for i in range(items.size()):
		var label := Label.new()
		label.text = str(items[i])
		label.add_theme_font_override("font", _font)
		label.add_theme_font_size_override("font_size", 12)
		label.add_theme_color_override("font_color", Color(250.0 / 255.0, 250.0 / 255.0, 250.0 / 255.0, 1.0))
		add_child(label)
		_item_labels.append(label)
	_redraw()


func _redraw() -> void:
	for i in range(_items.size()):
		var rect := _item_rect(i)
		var label: Label = _item_labels[i]
		# Text is centred on the selector panel, like menuPrintText.
		var w := _font.get_string_size(str(_items[i]), HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
		label.position = Vector2(rect.position.x + (105.0 - w) / 2.0, rect.position.y + (27.0 - 12.0) / 2.0)
	var rect := _item_rect(_selection)
	_selector.position = rect.position


func _enter_selection() -> void:
	if _mode == "principal":
		if _selection == 0:
			_set_items(MapData.list_static_maps() + PackedStringArray(["Back"]), "single")
		elif _selection == 1:
			_set_items(MapData.list_custom_maps() + PackedStringArray(["Back"]), "custom")
		else:
			_quit()
	else:
		if _selection == _items.size() - 1:
			_set_items(["Single Player", "Custom Maps", "Quit"], "principal")
			return
		var map_id := str(_items[_selection])
		var kind := MapData.MAP_TYPE_STATIC if _mode == "single" else MapData.MAP_TYPE_CUSTOM
		# The C loader fails on maps whose data files are missing; stay
		# on the menu with a readable error instead of starting a broken race.
		if MapData.load_map(map_id, kind) == null:
			_error_label.text = "Cannot load map: %s" % map_id
			_error_label.show()
			_error_ms = 0.0
			return
		var race_scene: PackedScene = load("res://scenes/race.tscn")
		var race = race_scene.instantiate()
		race.map_id = map_id
		race.map_kind = kind
		get_tree().root.add_child(race)
		get_tree().current_scene = race
		queue_free()


func _process(delta: float) -> void:
	if _error_label != null and _error_label.visible:
		_error_ms += delta * 1000.0
		if _error_ms > 2000.0:
			_error_label.hide()


func _quit() -> void:
	get_tree().quit()


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key := event as InputEventKey
	if not key.pressed or key.echo:
		return
	match key.keycode:
		KEY_UP:
			_selection = _selection - 1 if _selection > 0 else _items.size() - 1
			_redraw()
		KEY_DOWN:
			_selection = _selection + 1 if _selection < _items.size() - 1 else 0
			_redraw()
		KEY_ENTER, KEY_KP_ENTER, KEY_RIGHT:
			_enter_selection()
		KEY_LEFT, KEY_ESCAPE, KEY_BACKSPACE:
			if _mode != "principal":
				_set_items(["Single Player", "Custom Maps", "Quit"], "principal")
			else:
				_quit()
