class_name Crossing
extends RefCounted
## A place where two ropes cross. One rope lies on top. A crossing persists
## while the two ropes still intersect near the tracked segments; it slides
## along the segments as the ropes move.

var rope_a: Rope
var seg_a: int
var rope_b: Rope
var seg_b: int
var top: Rope
## Intersection point, refreshed every step (for drawing and debug).
var point: Vector2
## Marked for removal during a tracking pass.
var dead: bool = false
## Segments within this many indices of the crossing (on each rope) overlap on purpose and
## don't collide. More for shallow crossing angles, where the ropes run alongside for longer.
var overlap_segs: int = 2


func _init(p_rope_a: Rope, p_seg_a: int, p_rope_b: Rope, p_seg_b: int, p_top: Rope, p_point: Vector2) -> void:
	rope_a = p_rope_a
	seg_a = p_seg_a
	rope_b = p_rope_b
	seg_b = p_seg_b
	top = p_top
	point = p_point


func bottom() -> Rope:
	return rope_b if top == rope_a else rope_a


func top_segment() -> int:
	return seg_a if top == rope_a else seg_b


func bottom_segment() -> int:
	return seg_b if top == rope_a else seg_a


func segment_of(rope: Rope) -> int:
	return seg_a if rope == rope_a else seg_b


## The other rope of this crossing (`rope` must be one of its two ropes).
func other_rope(rope: Rope) -> Rope:
	return rope_b if rope == rope_a else rope_a
