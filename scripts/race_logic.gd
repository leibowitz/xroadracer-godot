class_name RaceSimulation
extends RefCounted
## Frame-accurate race simulation, mirroring original/src/start.c and key.c.
##
## One physics tick (16 ms frame) performs, in order:
##   playersMove()  - AI / player input adjusts speed and rotation
##   updateCarPosition() - move_advanced(): one displacement step per car
##   updateByFrame() - for each of frameTime sub-iterations:
##       moveAllCarOneFrame(), checkCollisionBetweenCars(),
##       checkCollisionMap(), carOnEdge(), checkPointsNow()
## The numbers below are the C constants (car_move.c, key.c).

const FRAME_TIME_MS := 16
const TURN_DIVISOR := 8.0
const MAX_TOURS_VALUE := 10

# Car state as a RefCounted object; stores the same fields as struct_car.
class Car extends RefCounted:
	var index := 0
	var player_name := ""
	var is_computer := false
	var x := 0.0
	var y := 0.0
	var last_x := 0.0
	var last_y := 0.0
	var velx := 0.0
	var vely := 0.0
	var speed := 0.0
	var speed_max := 7.0
	var rotation := 0.0
	var finished := false
	var position := 0
	var num_lap := 0
	var missed := 0
	var last_checkpoint_color := 0
	var last_checkpoint_x := 0.0
	var last_checkpoint_y := 0.0
	var last_checkpoint_rotation := 0.0
	var collision := false
	var debug_ai := false
	var max_d := 0
	var keys := {"up": false, "down": false, "left": false, "right": false}
	var lap_start_time := 0
	var last_lap_time := 0
	var lap_times := []
	var ai_rays := []
	var car_image := "ferrariyellow.png"


var map_data: MapData = null
var cars: Array = []
var time_elapsed := 0
var started := false
var countdown_seconds := 0
var countdown_ms := 0
var go_ms := 0
var what_light := 3
var players_finished := 0
var collision_offsets: Array = []

var _ai_state := {}


func setup(map: MapData) -> bool:
	map_data = map
	cars.clear()
	players_finished = 0
	time_elapsed = 0
	started = false
	countdown_seconds = 0
	countdown_ms = 0
	go_ms = 0
	what_light = 3
	collision_offsets = CarPhysics.shape_offsets()
	for i in range(map_data.start_cars.size()):
		var start: Dictionary = map_data.start_cars[i]
		var car := Car.new()
		car.index = i
		car.is_computer = i != 0
		if car.is_computer:
			car.player_name = "Computer %d" % (i)
		else:
			car.player_name = "Player %d" % (i + 1)
		car.x = float(start["x"])
		car.y = float(start["y"])
		car.last_x = car.x
		car.last_y = car.y
		car.rotation = float(start["rotation"])
		car.last_checkpoint_x = car.x
		car.last_checkpoint_y = car.y
		car.last_checkpoint_rotation = car.rotation
		car.speed_max = CarPhysics.MAX_SPEED_ROAD
		if car.is_computer:
			car.speed_max += 1.4
		car.car_image = "porschegreen.png" if car.is_computer else "ferrariyellow.png"
		car.lap_times = []
		for _b in range(MAX_TOURS_VALUE):
			car.lap_times.append(0)
		cars.append(car)
	return cars.size() > 0


# ---- movement (car_move.c) ----

func _car_turn(car: Car, millitime: int, turn: int) -> void:
	car.rotation += turn * (millitime / TURN_DIVISOR)
	while car.rotation > 360.0:
		car.rotation -= 360.0
	if car.rotation < 0.0:
		car.rotation += 360.0


func _move_advanced(car: Car, millitime: int) -> void:
	var rad := car.rotation * PI / 180.0
	var vx := cos(rad) * (car.speed / CarPhysics.FRAME_RATIO)
	var vy := sin(rad) * (car.speed / CarPhysics.FRAME_RATIO)
	_move_car(car, vx, vy)


func _move_car(car: Car, velx: float, vely: float) -> void:
	car.last_x = car.x
	car.last_y = car.y
	car.velx = velx
	car.vely = vely
	car.x += velx
	car.y += vely


func _car_move_fw(car: Car, millitime: int) -> void:
	if car.speed < car.speed_max:
		car.speed += CarPhysics.ADD_SPEED * float(millitime) / CarPhysics.FRAME_RATIO


func _car_move_bk(car: Car, millitime: int) -> void:
	car.speed -= CarPhysics.SPEED_DECEL * float(millitime) / CarPhysics.FRAME_RATIO
	if car.speed < CarPhysics.ADD_SPEED:
		car.speed = 0.0


func _forward_noaccel(car: Car, millitime: int) -> void:
	car.speed -= CarPhysics.REM_SPEED * float(millitime) / CarPhysics.FRAME_RATIO
	if car.speed < CarPhysics.ADD_SPEED:
		car.speed = 0.0


func _key_check(car: Car, frame_time: int) -> void:
	# key.c keyCheckCommand: the computer branch reads the AI key flags instead
	# of the hardware keyboard; the human branch reads the player's dict.
	var turn := 0
	var accel_brake := 0
	var keys = car.keys
	if keys["up"]:
		accel_brake += 1
	if keys["down"]:
		accel_brake -= 1
	if keys["left"]:
		turn -= 1
	if keys["right"]:
		turn += 1
	if accel_brake > 0:
		_car_move_fw(car, frame_time)
	elif accel_brake < 0:
		_car_move_bk(car, frame_time)
	else:
		_forward_noaccel(car, frame_time)
	if turn != 0:
		_car_turn(car, frame_time, turn)


# ---- checkpoints (start.c + checkpoints.c) ----

func _next_checkpoint(car: Car, color: int) -> void:
	car.last_checkpoint_color = color
	car.last_checkpoint_x = car.x
	car.last_checkpoint_y = car.y
	car.last_checkpoint_rotation = car.rotation
	car.missed = 0


func _missed_checkpoint_return(car: Car) -> void:
	if not car.is_computer:
		car.missed = 1
		return
	car.last_x = car.x
	car.last_y = car.y
	car.speed = CarPhysics.ADD_SPEED
	car.x = car.last_checkpoint_x
	car.y = car.last_checkpoint_y
	car.rotation = car.last_checkpoint_rotation


func _check_color_with_checkpoint(car: Car, r: int) -> void:
	# Faithful port of checkColorWithCheckpoint in start.c, incl. the 9-step
	# quirk that handles the stray "26" stripe in simsilver_checkp.png.
	var color_step := 8
	var old := car.last_checkpoint_color
	if old + color_step + 1 == r:
		color_step += 1
	if old + color_step < map_data.total_checkpoints:
		if old + color_step == r:
			_next_checkpoint(car, r)
		elif old != r:
			_missed_checkpoint_return(car)
		elif r == 0:
			pass
	elif r == 0:
		_next_checkpoint(car, r)
		if not car.finished:
			# Lap completion: record the lap time (the C code intended to
			# store it but had the statement commented out).
			car.last_lap_time = time_elapsed - car.lap_start_time
			if car.num_lap >= 0 and car.num_lap < car.lap_times.size():
				car.lap_times[car.num_lap] = car.last_lap_time
			car.lap_start_time = time_elapsed
			car.num_lap += 1
	elif old != r:
		_missed_checkpoint_return(car)
	if car.num_lap == MAX_TOURS_VALUE and not car.finished:
		car.finished = true
		players_finished += 1
		car.position = players_finished


func _checkpoint_value(x: int, y: int) -> int:
	if map_data.checkpoint_bytes.is_empty():
		return 248
	var size := map_data.checkpoint_size
	if x < 0 or y < 0 or x >= size.x or y >= size.y:
		return 0
	return int(map_data.checkpoint_bytes[y * size.x + x])


func _get_check_color(car: Car) -> void:
	var r := _checkpoint_value(int(round(car.x)), int(round(car.y)))
	# The original code used SDL's RGB decoding; the stripe colours are
	# greyscale, so r == g == b holds by construction.
	if r < 200 and r >= 0:
		_check_color_with_checkpoint(car, r)


# ---- collisions ----

func _car_reaction_move(car: Car, ang: float, dif: float, coef: int, frame_time: int) -> void:
	var angular := 0
	if absf(ang) < dif:
		angular = 0
	elif ang > dif:
		angular = coef
	else:
		angular = -coef
	car.rotation += angular * 2.0 * car.speed
	if angular == 0:
		car.speed = 0.0


func _car_reaction(car: Car, cos_v: float, sin_v: float, frame_time: int) -> void:
	var coef := 2
	var dif := 0.5
	if sin_v < 0.0 and car.y < 20.0:
		_car_reaction_move(car, cos_v, dif, coef, frame_time)
	elif sin_v > 0.0 and car.y > map_data.height - 20.0:
		_car_reaction_move(car, cos_v, dif, -coef, frame_time)
	if cos_v < 0.0 and car.x < 20.0:
		_car_reaction_move(car, sin_v, dif, -coef, frame_time)
	elif cos_v > 0.0 and car.x > map_data.width - 20.0:
		_car_reaction_move(car, sin_v, dif, coef, frame_time)


func _car_on_edge(frame_time: int) -> void:
	# Port of car.c carOnEdge, including its offset computation.
	for one in cars:
		var car := one as Car
		var rad := car.rotation * PI / 180.0
		var my_sin := sin(rad)
		var my_cos := cos(rad)
		var rsin := -my_sin if car.rotation > 180.0 else my_sin
		var offset_y := 10 - roundi(10.0 * rsin)
		if car.y < 20.0 - offset_y:
			_car_reaction(car, my_cos, my_sin, frame_time)
			car.y = 20.0 - offset_y
		elif car.y > map_data.height - 20.0 + offset_y:
			_car_reaction(car, my_cos, my_sin, frame_time)
			car.y = map_data.height - 20.0 + offset_y
		var rcos := -my_cos if (car.rotation < 270.0 and car.rotation > 90.0) else my_cos
		var offset_x := 10 - roundi(10.0 * rcos)
		if car.x < 20.0 - offset_x:
			_car_reaction(car, my_cos, my_sin, frame_time)
			car.x = 20.0 - offset_x
		elif car.x > map_data.width - 20.0 + offset_x:
			_car_reaction(car, my_cos, my_sin, frame_time)
			car.x = map_data.width - 20.0 + offset_x


func _has_collision_at(x: int, y: int) -> bool:
	if map_data.collision_bytes.is_empty():
		return false
	if x < 0 or y < 0 or x >= map_data.collision_size.x or y >= map_data.collision_size.y:
		return false
	return map_data.collision_bytes[y * map_data.collision_size.x + x] == 1


func _check_collision_map() -> bool:
	var hit_any := false
	if map_data.collision_bytes.is_empty():
		return false
	for raw_car in cars:
		var car: Car = raw_car
		var rad := car.rotation * PI / 180.0
		var cos_v := cos(rad)
		var sin_v := sin(rad)
		var hit := false
		for off in collision_offsets:
			var local: Vector2 = off
			var wx: float = car.x + local.x * cos_v - local.y * sin_v
			var wy: float = car.y + local.x * sin_v + local.y * cos_v
			if _has_collision_at(int(round(wx)), int(round(wy))):
				hit = true
				break
		if hit:
			car.collision = true
			hit_any = true
	return hit_any


func _check_collision_between_cars(frame_time: int) -> void:
	for i in range(cars.size()):
		for j in range(i + 1, cars.size()):
			var a: Car = cars[i]
			var b: Car = cars[j]
			var pa := CarPhysics.shape_polygon(a)
			var pb := CarPhysics.shape_polygon(b)
			if CarPhysics.convex_polygons_overlap(pa, pb):
				var disp: Vector2 = CarPhysics.find_displacement(a, b)
				# car.c carCollision: each car is moved by half the
				# displacement, always when find_displacement succeeds.
				if disp != null:
					a.x -= disp.x / 2.0
					a.y -= disp.y / 2.0
					b.x += disp.x / 2.0
					b.y += disp.y / 2.0


func _move_all_car_one_frame() -> void:
	for car in cars:
		if not car.collision:
			car.x += car.velx
			car.y += car.vely


func _update_by_frame(frame_time: int) -> void:
	for car in cars:
		car.collision = false
	for _bcl in range(frame_time):
		_move_all_car_one_frame()
		_check_collision_between_cars(frame_time)
		_check_collision_map()
		_car_on_edge(frame_time)
		for car in cars:
			if not car.finished:
				_get_check_color(car)


# ---- AI ----

func _road_value(x: int, y: int) -> int:
	# Mirrors the C getpixel() failure mode: out of bounds returns 0 (black).
	if map_data.road_bytes.is_empty():
		return 0
	if x < 0 or y < 0 or x >= map_data.road_size.x or y >= map_data.road_size.y:
		return 0
	return int(map_data.road_bytes[y * map_data.road_size.x + x])


# ---- frame stepping ----

func update_countdown(frame_time: int) -> void:
	# Count seconds (1s steps) while the race is not started. This matches
	# startRace where the 1 second boundary marks light 3, 2, 1, then GO.
	countdown_ms += frame_time
	if countdown_ms >= 1000:
		countdown_ms = 0
		countdown_seconds += 1
		if countdown_seconds == 3:
			started = true
			what_light = 0
			go_ms = 0
			for car in cars:
				car.lap_start_time = time_elapsed
		else:
			what_light = 3 - countdown_seconds


func is_light_visible() -> bool:
	if not started:
		return true
	return go_ms < 2000


func step(frame_time: int, human_input: Dictionary) -> void:
	# A physics tick. The original loop counted real time with SDL_GetTicks;
	# here frame_time is the fixed 16 ms physics frame.
	if not started:
		update_countdown(frame_time)
		return
	# tick GO timer
	go_ms += frame_time
	if go_ms > 10000:
		go_ms = 10000
	time_elapsed += frame_time
	# playersMove: computer first, then the player's keys
	for i in range(cars.size()):
		var car: Car = cars[i]
		if car.is_computer:
			AI.update(self, car)
		else:
			var keys: Dictionary = {}
			if human_input.has("up"):
				keys = human_input
			car.keys = {
				"up": bool(keys.get("up", false)),
				"down": bool(keys.get("down", false)),
				"left": bool(keys.get("left", false)),
				"right": bool(keys.get("right", false)),
			}
		_key_check(car, frame_time)
	# updateCarPosition
	for car in cars:
		_move_advanced(car, frame_time)
	# updateByFrame
	_update_by_frame(frame_time)
