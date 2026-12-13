class_name FixedPin
extends Pin
## Anchor (roadmap 3B.2): a stud fixed to the board. It can't be moved and belongs to no
## rope; ropes can't pass over it, so they wrap around it. Lives in RopeWorld.anchors.

const BODY: Color = Color("#6b7280")


func can_grab() -> bool:
	return false


func _draw() -> void:
	draw_circle(Vector2(2, 4), RADIUS, Color(0, 0, 0, 0.2))
	draw_circle(Vector2.ZERO, RADIUS, BODY.darkened(0.35))
	draw_circle(Vector2.ZERO, RADIUS - 5.0, BODY)
	for d in [Vector2(9, 9), Vector2(9, -9)]:
		draw_line(-d, d, BODY.darkened(0.5), 4.0, true)
