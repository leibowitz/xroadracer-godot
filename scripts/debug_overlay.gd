extends Node2D
## Draws the AI sight rays (F1/F2/A in the race) in world coordinates.
## The rays are exactly the seven scan directions the C AI uses; their
## lengths are the distances computerSight reported.

var race: Node = null


func _draw() -> void:
	if race == null or race._sim == null:
		return
	for car in race._sim.cars:
		if car.debug_ai:
			for ray in car.ai_rays:
				var angle_deg: float = ray["angle"]
				var distance: float = ray["distance"]
				var ang := deg_to_rad(angle_deg)
				var start := Vector2(car.x, car.y)
				var end := start + Vector2(cos(ang), sin(ang)) * distance
				draw_line(start, end, Color.YELLOW, 1.0)
