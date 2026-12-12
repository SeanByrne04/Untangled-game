class_name StarRow
extends Control
## Draws 1-3 earned stars (filled) out of 3 (empty outlines). Purely cosmetic.

const STAR_RADIUS: float = 34.0
const GAP: float = 18.0
const FILL: Color = Color("#f5b301")
const EMPTY: Color = Color("#d9d6cf")
const OUTLINE: Color = Color("#7a5a00")

var earned: int = 0:
	set(value):
		earned = value
		queue_redraw()


func _draw() -> void:
	var width: float = 3.0 * STAR_RADIUS * 2.0 + 2.0 * GAP
	var x0: float = (size.x - width) * 0.5 + STAR_RADIUS
	for k in 3:
		var c: Vector2 = Vector2(x0 + k * (STAR_RADIUS * 2.0 + GAP), size.y * 0.5)
		var pts: PackedVector2Array = _star(c, STAR_RADIUS, STAR_RADIUS * 0.45)
		draw_colored_polygon(pts, FILL if k < earned else EMPTY)
		pts.append(pts[0])
		draw_polyline(pts, OUTLINE if k < earned else EMPTY.darkened(0.25), 3.0, true)


static func _star(c: Vector2, outer: float, inner: float) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array()
	for i in 10:
		var r: float = outer if i % 2 == 0 else inner
		var a: float = -PI / 2.0 + i * PI / 5.0
		pts.append(c + Vector2(cos(a), sin(a)) * r)
	return pts
