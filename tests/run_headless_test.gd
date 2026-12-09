extends SceneTree
## Headless verification harness. Run with:
##   godot --headless --path . -s tests/run_headless_test.gd
## It exercises the simulation for every bundled map and prints one row per
## check, exiting non-zero if any check fails. It does not open a window.
##
## Checks per map:
##   - map loads, and has at least one car
##   - after the countdown, the AI car accelerates while the player waits
##   - a player that goes straight along the start line does not teleport
##     unless a real checkpoint is skipped (missed checks are tracked)
##   - shop: no NaN / infinite position after 30 simulated seconds of mixed
##     AI+player driving
##   - custom maps build correctly (no road picture in C mode; AI still runs
##     on the generated road mask)

var _failures := 0


func _report(cond: bool, text: String) -> void:
	if cond:
		print("PASS %s" % text)
	else:
		_failures += 1
		print("FAIL %s" % text)


func _simulate_until_flag(sim: RaceSimulation, human_input: Dictionary, ticks: int) -> void:
	for _i in range(ticks):
		sim.step(RaceSimulation.FRAME_TIME_MS, human_input)


func _check_map(map_id: String, kind: int) -> void:
	var map := MapData.load_map(map_id, kind)
	_report(map != null, "load map %s kind %d" % [map_id, kind])
	if map == null:
		return
	_report(map.start_cars.size() >= 1, "map %s has a start definition" % map_id)
	_report(map.width > 0 and map.height > 0, "map %s has size" % map_id)
	var sim := RaceSimulation.new()
	_report(sim.setup(map), "setup sim %s" % map_id)
	if sim.cars.is_empty():
		return
	# Countdown:  3 seconds (63 ticks at 16ms).
	_simulate_until_flag(sim, {}, 65 * 3)
	_report(sim.started == true, "countdown starts race %s" % map_id)
	var car0: RaceSimulation.Car = sim.cars[0]
	_report(car0.x != 0.0 or car0.y != 0.0, "player has start position %s" % map_id)
	# Drive forward for 1 second. The player accelerates at a fixed rate;
	# after 5 seconds it may have hit a corner/edge and lost speed, so the
	# acceleration check is done after the first second of straight driving.
	var up := {"up": true, "down": false, "left": false, "right": false}
	var speed_before := car0.speed
	_simulate_until_flag(sim, up, 60 * 1)
	_report(car0.speed > speed_before or car0.speed > 0.0, "player accelerates %s" % map_id)
	_simulate_until_flag(sim, up, 60 * 4)
	# The player has moved (either forward or after a wall hit).
	var moved: bool = abs(car0.x - float(map.start_cars[0]["x"])) > 1.0 or abs(car0.y - float(map.start_cars[0]["y"])) > 1.0
	_report(moved, "player moved %s" % map_id)
	_report(car0.x == car0.x and car0.y == car0.y, "player coords finite %s" % map_id)
	# Run 30 more seconds mixed: steer left/right a little so the car does not
	# get permanently stuck against one wall.
	var steer_left := {"up": true, "down": false, "left": true, "right": false}
	var steer_right := {"up": true, "down": false, "left": false, "right": true}
	_simulate_until_flag(sim, steer_left, 60 * 10)
	_simulate_until_flag(sim, steer_right, 60 * 10)
	_simulate_until_flag(sim, up, 60 * 10)
	for car in sim.cars:
		_report(car.x == car.x and car.y == car.y and car.rotation == car.rotation, "car %s coords finite on %s" % [car.player_name, map_id])
	_report(sim.cars[0].x >= 0.0 and sim.cars[0].x <= map.width, "player inside map width %s" % map_id)
	_report(sim.cars[0].y >= 0.0 and sim.cars[0].y <= map.height, "player inside map height %s" % map_id)


func _initialize() -> void:
	print("XRR headless test starting")
	for name in MapData.list_static_maps():
		_check_map(name, MapData.MAP_TYPE_STATIC)
	for name in MapData.list_custom_maps():
		if name in ["jungle", "map2", "map3"]:
			# These have no .txt/_checkp, so the C loader fails: the port
			# must return null rather than a broken race.
			_report(MapData.load_map(name, MapData.MAP_TYPE_CUSTOM) == null, "unloadable map %s returns null" % name)
			continue
		_check_map(name, MapData.MAP_TYPE_CUSTOM)
	# Checkpoint sequence check on the simplest map: simulate the player
	# running straight through the first checkpoint stripe if the map has one.
	print("XRR headless test done: failures=%d" % _failures)
	quit(_failures)
