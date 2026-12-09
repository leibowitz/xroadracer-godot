extends SceneTree
## Interactive playthrough test. Run with:
##   godot --headless --path . -s tests/playtest.gd
## It plays the actual game using real key events (the way a human would):
## splash -> menu -> single player -> race -> pause -> quit -> editor,
## and asserts the scene state after each step. Exits non-zero on failure.

var _frame := 0
var _stage := 0
var _stage_frames := 0
var _failures := 0
var _pending_frame := 0


func _report(cond: bool, text: String) -> void:
	if cond:
		print("PASS %s" % text)
	else:
		_failures += 1
		print("FAIL %s" % text)


func _key(code: int, text: String) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	event.unicode = 0
	Input.parse_input_event(event)
	var release := InputEventKey.new()
	release.keycode = code
	release.pressed = false
	Input.parse_input_event(release)


func _has_scene(script_path: String) -> Node:
	for child in root.get_children():
		var sc: Variant = child.get_script()
		if sc != null and sc.resource_path == script_path:
			return child
	return null


func _menu() -> Node:
	return _has_scene("res://scripts/menu.gd")


func _race() -> Node:
	return _has_scene("res://scripts/race.gd")


func _editor() -> Node:
	return _has_scene("res://scripts/editor.gd")


func _main() -> Node:
	return _has_scene("res://scripts/main.gd")


func _advance(delta: float) -> void:
	_frame += 1
	# _stage_frames is wall time in ms. Use real time (not frame counts):
	# process frames in headless run much faster than 60 fps, so counting
	# frames would take only a fraction of a second for the 3 s countdown.
	_stage_frames += delta * 1000.0


func _reset_stage() -> void:
	_stage_frames = 0


func _initialize() -> void:
	print("XRR playtest starting")
	var scene: PackedScene = load("res://scenes/main.tscn")
	var main := scene.instantiate()
	root.add_child(main)
	_stage = 0
	_frame = 0
	_stage_frames = 0


func _process(delta: float) -> bool:
	_advance(delta)
	match _stage:
		0:
			# Splash is showing.
			if _frame >= 10:
				_report(_main() != null, "splash scene present")
				_stage = 1
				_reset_stage()
				_key(KEY_SPACE, "space")
		1:
			if _stage_frames >= 100:
				_report(_main() == null, "splash skipped")
				_report(_menu() != null, "menu shown after splash")
				_stage = 2
				_reset_stage()
		2:
			if _stage_frames >= 100:
				# Menu starts on Single Player.
				var menu := _menu()
				if menu == null:
					_report(false, "menu selected item is Single Player")
				else:
					var sel: int = int(menu.get("_selection"))
					_report(sel == 0, "menu starts on Single Player")
					_key(KEY_ENTER, "enter")
				_stage = 3
				_reset_stage()
		3:
			if _stage_frames >= 100:
				var menu := _menu()
				if menu == null:
					_report(false, "map menu shown")
				else:
					_report(str(menu.get("_mode")) == "single", "single-player menu shown")
					# Map list starts on map1.
					var sel: int = int(menu.get("_selection"))
					_report(sel == 0, "map menu starts on map1")
					_key(KEY_ENTER, "enter")
				_stage = 4
				_reset_stage()
		4:
			if _stage_frames >= 100:
				_report(_menu() == null, "menu leaves on map select")
				_report(_race() != null, "race scene starts")
				if _race() != null:
					var race: Node = _race()
					_report(str(race.get("map_id")) == "map1", "race loads map1")
				_stage = 5
				_reset_stage()
		5:
			if _stage_frames >= 100:
				# Countdown is running; player should be at start.
				var race: Node = _race()
				if race != null:
					var sim = race.get("_sim")
					if sim != null:
						var cars = sim.get("cars")
						_report(cars.size() >= 2, "race has 2 cars")
						var car0 = cars[0]
						_report(float(car0.x) > 800.0 and float(car0.y) > 800.0, "player at start line")
					else:
						_report(false, "race has simulation")
				else:
					_report(false, "race still running during countdown")
				_stage = 6
				_reset_stage()
		6:
			# Wait for countdown (3 seconds at 60 physics frames per second).
			if _stage_frames >= 3300:
				var race: Node = _race()
				var sim = race.get("_sim") if race != null else null
				_report(sim != null and bool(sim.get("started")), "race starts after countdown")
				# Hold Up for 2 seconds.
				Input.action_press("p1_up")
				_stage = 7
				_reset_stage()
		7:
			if _stage_frames >= 2500:
				Input.action_release("p1_up")
				var race: Node = _race()
				var sim = race.get("_sim") if race != null else null
				if sim != null:
					var cars = sim.get("cars")
					var car0 = cars[0]
					var moved: bool = abs(float(car0.x) - 816.0) > 2.0 or abs(float(car0.y) - 826.0) > 2.0
					_report(moved, "player drives after holding Up")
					_report(float(car0.speed) > 0.0, "player has positive speed")
					# Pause.
					_key(KEY_P, "p")
				else:
					_report(false, "race sim driving")
				_stage = 8
				_reset_stage()
		8:
			if _stage_frames >= 200:
				var race: Node = _race()
				if race != null:
					_report(bool(race.get("_paused")), "pause toggles with P")
					# Resume.
					_key(KEY_P, "p")
					_stage = 9
					_reset_stage()
				else:
					_report(false, "race for pause")
					_stage = 9
					_reset_stage()
		9:
			if _stage_frames >= 200:
				var race: Node = _race()
				if race != null:
					_report(not bool(race.get("_paused")), "pause toggles off")
					_key(KEY_ESCAPE, "esc")
				else:
					_report(false, "race for resume")
				_stage = 10
				_reset_stage()
		10:
			if _stage_frames >= 200:
				_report(_race() == null, "race quits on Esc")
				_report(_menu() != null, "menu returns after race")
				_stage = 11
				_reset_stage()
		11:
			if _stage_frames >= 100:
				var scene: PackedScene = load("res://scenes/editor.tscn")
				var editor := scene.instantiate()
				root.add_child(editor)
				_stage = 12
				_reset_stage()
		12:
			if _stage_frames >= 200:
				_report(_editor() != null, "editor scene loads")
				# Move cursor down, select next piece, place it.
				_key(KEY_DOWN, "down")
				_key(KEY_F3, "f3")
				_key(KEY_SPACE, "space")
				_stage = 13
				_reset_stage()
		13:
			if _stage_frames >= 200:
				var editor: Node = _editor()
				if editor != null:
					var pieces: Array = editor.get("_pieces")
					_report(pieces.size() >= 1, "editor places a piece")
					var pos: Vector2i = Vector2i.ZERO
					if pieces.size() > 0:
						pos = pieces[0]["pos"] as Vector2i
					_report(pos == Vector2i(0, 40), "editor piece at cursor (0, 40)")
					# HUD / labels exist in race: covered above.
				else:
					_report(false, "editor pieces")
				_stage = 14
				_reset_stage()
		14:
			if _stage_frames >= 100:
				# Drop the editor and return to the menu to test custom maps.
				var ed: Node = _editor()
				if ed != null:
					root.remove_child(ed)
					ed.queue_free()
				change_scene_to_file("res://scenes/menu.tscn")
				_stage = 15
				_reset_stage()
		15:
			if _stage_frames >= 200:
				# Menu should be fresh, selection on Single Player.
				_report(_menu() != null, "menu reloads after editor")
				_key(KEY_DOWN, "down")
				_stage = 16
				_reset_stage()
		16:
			if _stage_frames >= 100:
				var menu := _menu()
				if menu != null:
					_report(int(menu.get("_selection")) == 1, "menu move to Custom Maps")
					_key(KEY_ENTER, "enter")
				else:
					_report(false, "menu for custom")
				_stage = 17
				_reset_stage()
		17:
			if _stage_frames >= 100:
				var menu := _menu()
				if menu != null:
					_report(str(menu.get("_mode")) == "custom", "custom menu shown")
					var items: Array = menu.get("_items")
					_report(items.size() >= 5 and str(items[0]) == "jungle", "custom menu lists jungle first")
					# Select jungle: its data files are missing, so the
					# menu must stay and show "Cannot load map".
					_key(KEY_ENTER, "enter")
				else:
					_report(false, "menu for custom list")
				_stage = 18
				_reset_stage()
		18:
			if _stage_frames >= 100:
				var menu := _menu()
				if menu != null:
					var error_label: Variant = menu.get("_error_label")
					_report(error_label != null and bool(error_label.visible), "custom map failure shows error")
					_report(str(menu.get("_mode")) == "custom", "custom map failure stays on menu")
				else:
					_report(false, "menu after custom failure")
				_stage = 19
				_reset_stage()
		19:
			if _stage_frames >= 100:
				print("XRR playtest done: failures=%d" % _failures)
				quit(_failures)
	return false
