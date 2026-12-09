extends Node2D
## Race scene. Mirrors original/src/start.c startRace() + text.c show_hud().
##
## Scenes are chosen by the menu, which sets map_id / map_kind before the race
## scene enters the tree (see menu.gd). The simulation itself is RaceSimulation;
## this file only owns the visuals and the input routing.
##
## Controls (same as README / key.c):
##   Arrows - drive.   P - pause.   A - AI debug (see README differences).
##   F1/F2 - AI debug for car 1/2 (sight rays, maxD and pressed keys).
##   H - HUD mode cycle: full -> panels -> off.   Esc - exit the race.

const VIEW_W := 640.0
const VIEW_H := 480.0

var map_id := "map1"
var map_kind := MapData.MAP_TYPE_STATIC

@onready var _map_sprite: Sprite2D = $Map
@onready var _cars_node: Node2D = $Cars
@onready var _debug_overlay: Node2D = $DebugOverlay
@onready var _camera: Camera2D = $Camera2D
@onready var _hud: CanvasLayer = $HUD

var _sim: RaceSimulation = null
var _font: Font = null
var _car_sprites: Array = []
var _paused := false
var _hud_mode := 2
var _debug_global := false
var _labels := {}
var _hud_icons := {}
var _light_rect: TextureRect = null
var _light_textures := {}
var _finished_banner: Label = null
var _load_failed := false
var _load_failed_ms := 0.0


func _ready() -> void:
	_font = load("res://assets/fonts/VeraBd.ttf") as Font
	_sim = RaceSimulation.new()
	if not _sim.setup(MapData.load_map(map_id, map_kind)):
		push_error("XRR: unable to load map %s" % map_id)
		var label := Label.new()
		label.text = "Unable to load map: %s" % map_id
		label.add_theme_font_override("font", _font)
		add_child(label)
		_load_failed = true
		return
	_debug_overlay.race = self
	_map_sprite.texture = _sim.map_data.background_texture
	_map_sprite.centered = true
	_map_sprite.position = Vector2(_sim.map_data.width / 2.0, _sim.map_data.height / 2.0)
	_setup_cars()
	_setup_hud()
	_setup_lights()
	_camera.enabled = true
	_camera.anchor_mode = Camera2D.ANCHOR_MODE_FIXED_TOP_LEFT
	_update_camera()


func _setup_cars() -> void:
	for car in _sim.cars:
		var spr := Sprite2D.new()
		spr.texture = load("res://assets/cars/%s" % car.car_image) as Texture2D
		spr.centered = true
		_cars_node.add_child(spr)
		_car_sprites.append(spr)


func _setup_lights() -> void:
	for name in ["three", "two", "one", "go"]:
		_light_textures[name] = load("res://assets/images/lights/start_light_%s.png" % name) as Texture2D
	_light_rect = TextureRect.new()
	_light_rect.texture = _light_textures["three"]
	_light_rect.set_size(Vector2(120, 40))
	_light_rect.position = Vector2((VIEW_W - 120.0) / 2.0, 0.0)
	_hud.add_child(_light_rect)


func _make_label() -> Label:
	var label := Label.new()
	label.add_theme_font_override("font", _font)
	label.add_theme_font_size_override("font_size", 12)
	label.add_theme_color_override("font_color", Color.WHITE)
	return label


func _setup_hud() -> void:
	# HUD icons (images/hud/speed.png and laps.png), alpha 190 like hud.c.
	var laps := TextureRect.new()
	laps.texture = load("res://assets/images/hud/laps.png") as Texture2D
	laps.modulate = Color(1, 1, 1, 190.0 / 255.0)
	laps.position = Vector2(VIEW_W - laps.texture.get_width() - 5, 5)
	_hud.add_child(laps)
	_hud_icons["laps"] = laps
	var speed := TextureRect.new()
	speed.texture = load("res://assets/images/hud/speed.png") as Texture2D
	speed.modulate = Color(1, 1, 1, 190.0 / 255.0)
	speed.position = Vector2(VIEW_W - speed.texture.get_width() - 5, VIEW_H - speed.texture.get_height() - 2)
	_hud.add_child(speed)
	_hud_icons["speed"] = speed
	for key in ["laptext", "speedtext", "laptime", "missed", "pause", "finished", "debug"]:
		var label := _make_label()
		_hud.add_child(label)
		_labels[key] = label
	_finished_banner = _make_label()
	_finished_banner.hide()
	_hud.add_child(_finished_banner)


func _screen_text_width(text: String) -> float:
	if _font == null:
		return text.length() * 7.0
	return _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x


func _place_right(label: Label, text: String, x: float, y: float) -> void:
	label.text = text
	label.position = Vector2(x - _screen_text_width(text), y)


func _update_camera() -> void:
	if _sim == null or _sim.cars.is_empty():
		return
	var player: RaceSimulation.Car = null
	for car in _sim.cars:
		if not car.is_computer:
			player = car
			break
	if player == null:
		return
	# Mirroring offset.c offsetSub: the view is the car position minus half
	# the view, clamped to [0, mapSize - viewSize].
	var view_size := Vector2(VIEW_W, VIEW_H)
	var map_size := Vector2(_sim.map_data.width, _sim.map_data.height)
	var off := Vector2()
	off.x = clamp(player.x - view_size.x / 2.0, 0.0, max(0.0, map_size.x - view_size.x))
	off.y = clamp(player.y - view_size.y / 2.0, 0.0, max(0.0, map_size.y - view_size.y))
	# A Camera2D at the top-left anchor shows the rectangle starting at its
	# position, so put it exactly at the computed offset.
	_camera.position = off


func _physics_process(delta: float) -> void:
	if _load_failed:
		_load_failed_ms += delta * 1000.0
		if _load_failed_ms > 2000.0:
			get_tree().change_scene_to_file("res://scenes/menu.tscn")
		return
	if _sim == null or _sim.cars.is_empty() or _paused:
		return
	var input := {"up": Input.is_action_pressed("p1_up"), "down": Input.is_action_pressed("p1_down"), "left": Input.is_action_pressed("p1_left"), "right": Input.is_action_pressed("p1_right")}
	_sim.step(RaceSimulation.FRAME_TIME_MS, input)
	for i in range(_sim.cars.size()):
		var car: RaceSimulation.Car = _sim.cars[i]
		var spr: Sprite2D = _car_sprites[i]
		spr.position = Vector2(car.x, car.y)
		spr.rotation_degrees = car.rotation
	_update_camera()
	_update_hud()
	_debug_overlay.queue_redraw()


func _update_hud() -> void:
	if _sim == null:
		return
	var show := _hud_mode != 0
	var hud_panel := _hud_mode == 1
	for icon in _hud_icons.values():
		icon.visible = show
	for key in ["laptext", "speedtext", "laptime", "missed"]:
		_labels[key].visible = show
	var player: RaceSimulation.Car = null
	for car in _sim.cars:
		if not car.is_computer:
			player = car
			break
	if player == null:
		return
	_labels["laptext"].text = "%d/%d" % [player.num_lap, RaceSimulation.MAX_TOURS_VALUE]
	if hud_panel:
		_labels["laptext"].add_theme_color_override("font_color", Color.WHITE)
	_labels["laptext"].position = Vector2(VIEW_W - 8.0 - _screen_text_width(_labels["laptext"].text), 7.0)
	if player.last_lap_time > 0:
		_labels["laptime"].text = "%d.%03d" % [player.last_lap_time / 1000, player.last_lap_time % 1000]
		_labels["laptime"].position = Vector2(VIEW_W - 8.0 - _screen_text_width(_labels["laptime"].text), 22.0)
	else:
		_labels["laptime"].text = ""
	_labels["speedtext"].text = "%3.0f" % (player.speed * 32.0)
	_labels["speedtext"].position = Vector2(VIEW_W - 30.0 - _screen_text_width(_labels["speedtext"].text), VIEW_H - 7.0 - 12.0)
	_labels["missed"].visible = show and player.missed == 1
	if player.missed == 1:
		_labels["missed"].text = "You missed a checkpoint !"
		_labels["missed"].position = Vector2(VIEW_W / 2.0 - _screen_text_width(_labels["missed"].text) / 2.0, VIEW_H / 2.0)
	_labels["finished"].text = ""
	for car in _sim.cars:
		if car.finished:
			_labels["finished"].text += "#%d: %s\n" % [car.position, car.player_name]
	_labels["finished"].visible = show and _labels["finished"].text != ""
	_labels["finished"].position = Vector2(10, 0)
	_labels["debug"].text = ""
	_labels["debug"].visible = false
	for car in _sim.cars:
		if car.is_computer and car.debug_ai:
			var label: Label = _labels["debug"]
			label.text = "%d" % car.max_d
			if car.keys["up"]:
				label.text += " UP"
			if car.keys["down"]:
				label.text += " DOWN"
			if car.keys["left"]:
				label.text += " LEFT"
			if car.keys["right"]:
				label.text += " RIGHT"
			label.position = Vector2(0, 0)
			label.visible = show
	var all_finished := _sim.players_finished > 0 and _sim.players_finished == _sim.cars.size()
	_finished_banner.visible = show and all_finished
	if all_finished:
		_finished_banner.text = "All cars finished - Press Esc to return to menu"
		_finished_banner.position = Vector2(VIEW_W / 2.0 - _screen_text_width(_finished_banner.text) / 2.0, VIEW_H / 2.0 + 20.0)
	_labels["pause"].visible = _paused
	if _paused:
		_labels["pause"].text = "Pause"
		_labels["pause"].position = Vector2(VIEW_W / 2.0 - _screen_text_width("Pause") / 2.0, VIEW_H / 2.0)
	if _sim.is_light_visible():
		_light_rect.visible = true
		match _sim.what_light:
			3:
				_light_rect.texture = _light_textures["three"]
			2:
				_light_rect.texture = _light_textures["two"]
			1:
				_light_rect.texture = _light_textures["one"]
			_:
				_light_rect.texture = _light_textures["go"]
	else:
		_light_rect.visible = false


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key := event as InputEventKey
	if not key.pressed or key.echo:
		return
	match key.keycode:
		KEY_ESCAPE:
			get_tree().change_scene_to_file("res://scenes/menu.tscn")
		KEY_P:
			_paused = not _paused
			_update_hud()
		KEY_A:
			_debug_global = not _debug_global
			for car in _sim.cars:
				car.debug_ai = _debug_global
			_debug_overlay.queue_redraw()
		KEY_H:
			_hud_mode = (_hud_mode + 1) % 3
			_update_hud()
		KEY_F1:
			if _sim.cars.size() > 0:
				_sim.cars[0].debug_ai = not _sim.cars[0].debug_ai
			_debug_overlay.queue_redraw()
		KEY_F2:
			if _sim.cars.size() > 1:
				_sim.cars[1].debug_ai = not _sim.cars[1].debug_ai
			_debug_overlay.queue_redraw()
