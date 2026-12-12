class_name UnderPass
extends RefCounted
## Threading: a held end was pulled back under the rope it was trapped under. Its old
## crossing is gone, and the slack between the end and where that crossing was
## (segments seg_from..seg_to of `rope`) slides freely under `over` - no collision, no new
## crossings - until it has cleared `over` completely.

var rope: Rope
var over: Rope
var seg_from: int
var seg_to: int
## Segments of `over` that the passing rope currently lies under (for drawing).
var over_segments: PackedInt32Array = PackedInt32Array()


func _init(p_rope: Rope, p_over: Rope, p_seg_from: int, p_seg_to: int) -> void:
	rope = p_rope
	over = p_over
	seg_from = mini(p_seg_from, p_seg_to)
	seg_to = maxi(p_seg_from, p_seg_to)


## True when segment `seg` of `r` slides under `other` because of this pass.
func covers(r: Rope, seg: int, other: Rope) -> bool:
	return r == rope and other == over and seg >= seg_from and seg <= seg_to
