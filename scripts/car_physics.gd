class_name CarPhysics
extends RefCounted
## Geometry helpers from the C original: calcul.c, collision.c, car_move.c.
## Reproduced faithfully, including the oddities the port intentionally keeps.

const FRAME_RATIO := 17.0
const ADD_SPEED := 0.007
const REM_SPEED := 0.005833
const SPEED_DECEL := 0.05
const MAX_SPEED_ROAD := 7.0
const MAX_SPEED_GRASS := 0.5
const ARAD := 57.29577951308232


static func rotated_xy(x: float, y: float, rotation: float) -> Vector2:
	var rad := rotation * PI / 180.0
	return Vector2(x * cos(rad) - y * sin(rad), x * sin(rad) + y * cos(rad))


static func get_coords(car) -> Array:
	# Corners of the 40x20 car rectangle, rotated (calcul.c get_coords).
	var x1 := -20.0
	var y1 := -10.0
	var x2 := 20.0
	var y2 := 10.0
	var a := rotated_xy(x1, y1, car.rotation) + Vector2(car.x, car.y)
	var b := rotated_xy(x1, y2, car.rotation) + Vector2(car.x, car.y)
	var c := rotated_xy(x2, y2, car.rotation) + Vector2(car.x, car.y)
	var d := rotated_xy(x2, y1, car.rotation) + Vector2(car.x, car.y)
	return [a, b, c, d]


static func orientation(p: Vector2, q: Vector2, r: Vector2) -> int:
	var val := (q.y - p.y) * (r.x - q.x) - (q.x - p.x) * (r.y - q.y)
	if val == 0.0:
		return 0
	return 1 if val > 0.0 else 2


static func _convex_next(p: Vector2, list_arr: Array) -> Vector2:
	var next_point: Vector2 = list_arr[0]
	for tmp in list_arr:
		if tmp != list_arr[0]:
			if next_point == p or orientation(p, tmp, next_point) == 2:
				next_point = tmp
	return next_point


static func convex_hull(points: Array) -> Array:
	if points.is_empty():
		return []
	var left_most: Vector2 = points[0]
	var xmin := 1e30
	for tmp in points:
		if tmp.x < xmin:
			xmin = tmp.x
			left_most = tmp
	var result := []
	var next_point: Vector2 = left_most
	var last: Vector2
	var i := 0
	while next_point != null and i < 10:
		i += 1
		result.append(next_point)
		last = next_point
		var nxt := _convex_next(next_point, points)
		next_point = nxt
		if next_point == left_most:
			break
	return result


static func minkowski_difference(p1: Array, p2: Array) -> Array:
	var result := []
	for pi in p1:
		for pj in p2:
			result.append(pi - pj)
	return result


static func get_point_on_segment(p: Vector2, q: Vector2) -> Vector2:
	# From calcul.c: intersection of the segment pq with the line through the
	# origin perpendicular to it. Coordinates with special cases as in C.
	var m1 := 0.0
	var m2 := 0.0
	var b := 0.0
	if q.x == p.x:
		return Vector2(p.x, 0.0)
	m1 = (q.y - p.y) / (q.x - p.x)
	b = p.y - m1 * p.x
	m2 = -(q.x - p.x) / (q.y - p.y)
	if q.y == p.y:
		return Vector2(0.0, b)
	var x := -b / (m1 - m2)
	return Vector2(x, m2 * x)


static func mk_minimum_displacement(p: Array) -> Vector2:
	# Returns the shortest vector from the origin to the hull, as the C code
	# does (mk_minimum_displacement).
	var smallest := 1e30
	var out := Vector2.ZERO
	var tmp_idx := 0
	while tmp_idx < p.size():
		var tmp: Vector2 = p[tmp_idx]
		var n: Vector2
		if tmp_idx == p.size() - 1:
			n = p[0]
		else:
			n = p[tmp_idx + 1]
		var pt := get_point_on_segment(tmp, n)
		var v := pt.length()
		if smallest > v:
			smallest = v
			out = pt
		tmp_idx += 1
	return out


static func find_displacement(car1, car2) -> Vector2:
	# Returns the minimum translation vector (calcul.c find_displacement).
	if car1 == null or car2 == null or car1 == car2:
		return Vector2.ZERO
	var p1 := get_coords(car1)
	var p2 := get_coords(car2)
	var diff := minkowski_difference(p1, p2)
	var hull := convex_hull(diff)
	return mk_minimum_displacement(hull)


static func rect_corners(car) -> Array:
	return get_coords(car)


static func shape_polygon(car) -> Array:
	# Rounded-rectangle outline of the visible car shape, centred on the car.
	# Used for the separating-axis overlap test (the C code used its bitmap
	# cmap; this keeps the car rectangular with its corners cut off).
	var local := [
		Vector2(-14, -10), Vector2(14, -10), Vector2(18, -9), Vector2(19.5, -6),
		Vector2(20, -2), Vector2(20, 2), Vector2(19.5, 6), Vector2(18, 9),
		Vector2(14, 10), Vector2(-14, 10), Vector2(-18, 9), Vector2(-19.5, 6),
		Vector2(-20, 2), Vector2(-20, -2), Vector2(-19.5, -6), Vector2(-18, -9),
	]
	var result := []
	for pt in local:
		result.append(rotated_xy(pt.x, pt.y, car.rotation) + Vector2(car.x, car.y))
	return result


static func convex_polygons_overlap(a: Array, b: Array) -> bool:
	# Separating axis test for two convex polygons.
	for polygon in [a, b]:
		for i in range(polygon.size()):
			var p1: Vector2 = polygon[i]
			var p2: Vector2 = polygon[(i + 1) % polygon.size()]
			var edge := p2 - p1
			var axis := Vector2(-edge.y, edge.x).normalized()
			var min_a := 1e30
			var max_a := -1e30
			for pt in a:
				var proj: float = (pt as Vector2).dot(axis)
				min_a = min(min_a, proj)
				max_a = max(max_a, proj)
			var min_b := 1e30
			var max_b := -1e30
			for pt in b:
				var proj: float = (pt as Vector2).dot(axis)
				min_b = min(min_b, proj)
				max_b = max(max_b, proj)
			if max_a < min_b or max_b < min_a:
				return false
	return true


static func shape_offsets() -> Array:
	# Local sample offsets inside the car shape, on a 2 pixel lattice.
	# (For the map-collision test; the C code used the full bitmap.)
	var offsets := []
	for y in range(-9, 10, 2):
		for x in range(-19, 20, 2):
			# Cut the corners of the rectangle off, approximating the rounded shape.
			if abs(x) > 16 and abs(y) > 7:
				continue
			offsets.append(Vector2(x, y))
	return offsets
