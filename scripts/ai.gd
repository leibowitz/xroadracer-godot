class_name AI
extends RefCounted
## Computer driver. Port of original/src/computer.c computerIa/computerView.
## The AI does not follow a path; it scans the road image (white road / black
## off-road) in seven directions (-60 to +60 deg in 20 deg steps, 0..200 px)
## and picks the direction with the longest (on road) or shortest (off road)
## stretch, steering toward it. On road and turning it coasts (the C code
## sets no accelerate key in that case); straight ahead it accelerates.

const ARAD := 57.29577951308232


static func _sight(sim, car, start: int, stop: int, angle_deg: float, base_color: int) -> int:
	# computerSight: returns the last distance whose pixel matches base_color,
	# or -1 if the very first step already differs. Distances/angles in degrees.
	var ang := angle_deg / ARAD
	var cos_v := cos(ang)
	var sin_v := sin(ang)
	var distance := -1
	for bcl in range(start, stop):
		var fx := int(car.x) + roundi(float(bcl) * cos_v)
		var fy := int(car.y) + roundi(float(bcl) * sin_v)
		var col: int = sim._road_value(fx, fy)
		if col != base_color:
			break
		else:
			distance = bcl
	return distance


static func _fuzzy_grade(x: int, x0: int, x1: int) -> float:
	if x <= x0:
		return 0.0
	if x >= x1:
		return 1.0
	return (float(x) / float(x1 - x0)) - (float(x0) / float(x1 - x0))


static func _fuzzy_reverse_grade(x: int, x0: int, x1: int) -> float:
	if x <= x0:
		return 1.0
	if x >= x1:
		return 0.0
	return (-float(x) / float(x1 - x0)) + (float(x1) / float(x1 - x0))


static func _computer_view(sim, car: RaceSimulation.Car) -> void:
	var x := int(round(car.x))
	var y := int(round(car.y))
	var start := 0
	var stop := 200
	var base_color: int = sim._road_value(x, y)
	var black := 0
	var is_off_road: bool = base_color == black
	car.keys = {"up": false, "down": false, "left": false, "right": false}
	var max_d := stop if is_off_road else 0
	var distance := 0
	var max_side := 0
	car.ai_rays = []
	for bcl in range(-60, 61, 20):
		var d := _sight(sim, car, start, stop, car.rotation + bcl, base_color)
		car.ai_rays.append({"angle": car.rotation + bcl, "distance": max(d, 0)})
		if bcl == 0:
			distance = d
		if not is_off_road:
			if d > max_d:
				max_d = d
				max_side = bcl
		else:
			if d < max_d:
				max_d = d
				max_side = bcl
	car.max_d = max_d
	# Fuzzy values are computed by the C code but not used in decisions.
	var _near_max := _fuzzy_reverse_grade(max_d, 30, 70)
	var _far_max := _fuzzy_grade(max_d, 100, 150)
	var _near_fwd := _fuzzy_reverse_grade(distance, 30, 70)
	var _far_fwd := _fuzzy_grade(distance, 100, 150)
	if max_side != 0:
		if max_side > 0:
			car.keys["right"] = true
		else:
			car.keys["left"] = true
		if is_off_road:
			car.keys["up"] = true
	else:
		if not is_off_road:
			# distance < stop/10 and speed > 20 can never happen (speed tops at 8.4),
			# so the C code always accelerates here too; reproduce that.
			car.keys["up"] = true
		else:
			car.keys["up"] = true


static func update(sim, car: RaceSimulation.Car) -> void:
	if sim.map_data == null:
		return
	if sim.map_data.road_bytes.is_empty():
		# The C code returns early in this case: keys stay 0 and the car coasts
		# to a stop (custom maps have no road picture there).
		car.keys = {"up": false, "down": false, "left": false, "right": false}
		return
	_computer_view(sim, car)
