class_name FixedPin
extends Pin
## A stud fixed to the board; it can't be moved. Either an anchor (roadmap 3B.2: no rope,
## in RopeWorld.anchors, ropes wrap around it) or the fixed end of a rope (3B.3: pin type
## "fixed", drawn in the rope's colour, counts as already solved).

const BODY: Color = Color("#6b7280")


func can_grab() -> bool:
	return false


## A rope's fixed end needs no slot.
func is_in_matching_slot() -> bool:
	return rope != null


func _draw() -> void:
	draw_circle(Vector2(2, 4), RADIUS, Color(0, 0, 0, 0.2))
	var body: Color = BODY if rope == null else color.darkened(0.2)
	draw_circle(Vector2.ZERO, RADIUS, BODY.darkened(0.35))
	draw_circle(Vector2.ZERO, RADIUS - 5.0, body)
	for d in [Vector2(9, 9), Vector2(9, -9)]:
		draw_line(-d, d, BODY.darkened(0.5), 4.0, true)
