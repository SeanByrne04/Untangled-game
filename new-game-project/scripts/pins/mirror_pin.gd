class_name MirrorPin
extends Pin
## Mirror ("anti-gravity") pin (roadmap 3B.4): while held it moves opposite to the finger,
## mirrored around where it was grabbed. Left moves it right, up moves it down.

var grab_origin: Vector2 = Vector2.ZERO


func on_grab() -> void:
	super()
	grab_origin = position


func on_drag(pos: Vector2) -> void:
	drag_target = grab_origin * 2.0 - pos


func _draw() -> void:
	super()
	# Two opposed arrows: this one does the opposite.
	for side in [-1.0, 1.0]:
		var tip: float = 15.0 * side
		draw_line(Vector2(3.0 * side, 0), Vector2(tip, 0), Color.WHITE, 3.0, true)
		draw_colored_polygon(PackedVector2Array([Vector2(tip + 4.0 * side, 0), Vector2(tip - 4.0 * side, -6), Vector2(tip - 4.0 * side, 6)]), Color.WHITE)
