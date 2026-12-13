class_name Rope
extends RefCounted
## One rope: an ordered chain of points with a per-point layer height. Both end points
## are attached to pins (see Pin). The simulation runs in RopeWorld on flat arrays;
## `points` here is RopeWorld's copy for drawing, debug and tests, refreshed every step.

## Height given to the held pin's end. Anything at or above this is "lifted" and never
## collides with other ropes, so the pin can travel over them.
const LIFT_HEIGHT: float = 1000.0

## Elastic rope (pin-types skill): stretches up to ELASTIC_MAX_STRETCH x its rest length
## under tension and springs back when released.
const ELASTIC_MAX_STRETCH: float = 1.5

var color: Color
var thickness: float
var elastic: bool = false
## Ghost rope (roadmap 3B.5): once locked in its slots, anything touching it knocks it
## loose and it falls to the bottom of the board, passing through everything on the way.
var ghost: bool = false
var falling: bool = false
var rest_length: float
var segment_length: float

var points: PackedVector2Array = PackedVector2Array()
var heights: PackedFloat32Array = PackedFloat32Array()
## Draw order of this rope (lowest first). Never changes during play.
var base_height: float = 0.0

var pin_start: Pin
var pin_end: Pin

## Where this rope's points start in RopeWorld's flat arrays (set by RopeWorld.add_rope).
var first: int = 0


func _init(p_color: Color, p_rest_length: float, p_point_count: int, p_thickness: float) -> void:
	color = p_color
	rest_length = p_rest_length
	thickness = p_thickness
	points.resize(p_point_count)
	heights.resize(p_point_count)
	segment_length = rest_length / float(p_point_count - 1)


## Lays the rope evenly along a polyline. The rope's length becomes the path's length,
## so levels define rope length by drawing the starting shape. Point count follows from
## the target segment length.
static func along_path(p_color: Color, path: PackedVector2Array, target_segment: float, p_thickness: float) -> Rope:
	var total: float = 0.0
	for k in path.size() - 1:
		total += path[k].distance_to(path[k + 1])
	var count: int = maxi(3, roundi(total / target_segment) + 1)
	var rope: Rope = Rope.new(p_color, total, count, p_thickness)
	var seg: int = 0
	var seg_start: float = 0.0
	for i in count:
		var d: float = rope.segment_length * float(i)
		while seg < path.size() - 2 and d > seg_start + path[seg].distance_to(path[seg + 1]):
			seg_start += path[seg].distance_to(path[seg + 1])
			seg += 1
		var seg_len: float = path[seg].distance_to(path[seg + 1])
		var t: float = clampf((d - seg_start) / seg_len, 0.0, 1.0) if seg_len > 0.0 else 0.0
		rope.points[i] = path[seg].lerp(path[seg + 1], t)
		rope.heights[i] = 0.0
	return rope


func point_count() -> int:
	return points.size()


func segment_count() -> int:
	return points.size() - 1


func is_lifted(index: int) -> bool:
	return heights[index] >= LIFT_HEIGHT


func is_segment_lifted(seg: int) -> bool:
	return is_lifted(seg) or is_lifted(seg + 1)


## Inverse mass: 0 for points held by a pin, 1 otherwise.
func inv_mass(index: int) -> float:
	if index == 0 and pin_start != null:
		return 0.0
	if index == points.size() - 1 and pin_end != null:
		return 0.0
	return 1.0


## Current polyline length divided by rest length (1.0 = exact).
func stretch_ratio() -> float:
	var total: float = 0.0
	for i in points.size() - 1:
		total += points[i].distance_to(points[i + 1])
	return total / rest_length


## Point index of a pin's end of this rope, or -1.
func end_index_of(pin: Pin) -> int:
	if pin == pin_start:
		return 0
	if pin == pin_end:
		return points.size() - 1
	return -1
