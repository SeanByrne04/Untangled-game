class_name UnderPass
extends RefCounted
## Releasing a crossing with the held end. The held end was pulled back across the rope
## it crossed, on the same side as that crossing: under it (threading, `on_top` false) or
## over it (`on_top` true). The old crossing is gone, and the slack between the end and
## where it was (segments seg_from..seg_to of `rope`) slides freely under or over `over` -
## no collision, no new crossings - until it has cleared `over` completely.

var rope: Rope
var over: Rope
var seg_from: int
var seg_to: int
## True when `rope` passes over `over` instead of under it.
var on_top: bool = false
## Segments of `over` the passing rope currently crosses, and the passing rope's own
## segments there (for drawing whichever lies on top).
var over_segments: PackedInt32Array = PackedInt32Array()
var rope_segments: PackedInt32Array = PackedInt32Array()


func _init(p_rope: Rope, p_over: Rope, p_seg_from: int, p_seg_to: int, p_on_top: bool = false) -> void:
	rope = p_rope
	over = p_over
	on_top = p_on_top
	seg_from = mini(p_seg_from, p_seg_to)
	seg_to = maxi(p_seg_from, p_seg_to)


## True when segment `seg` of `r` slides under `other` because of this pass.
func covers(r: Rope, seg: int, other: Rope) -> bool:
	return r == rope and other == over and seg >= seg_from and seg <= seg_to
