class_name Rope
extends RefCounted
## One rope: an ordered chain of verlet points with a per-point layer height.
## Both end points are attached to pins (see Pin). Pure data + integration;
## collision and crossings live in RopeWorld because they involve rope pairs.

## Height given to points near a held pin. Anything at or above this is "lifted"
## and never collides with other ropes (lift rule).
const LIFT_HEIGHT: float = 1000.0

var color: Color
var thickness: float
var rest_length: float
var segment_length: float

var points: PackedVector2Array = PackedVector2Array()
var prev_points: PackedVector2Array = PackedVector2Array()
var heights: PackedFloat32Array = PackedFloat32Array()
## Base layer of this rope, used to break ties when ordering ropes.
var base_height: float = 0.0

var pin_start: Pin
var pin_end: Pin

# Snapshot for undoing a step that would overstretch the rope (copy-on-write, cheap).
var _saved_points: PackedVector2Array = PackedVector2Array()
var _saved_prev: PackedVector2Array = PackedVector2Array()


func _init(p_color: Color, p_rest_length: float, p_point_count: int, p_thickness: float) -> void:
	color = p_color
	rest_length = p_rest_length
	thickness = p_thickness
	points.resize(p_point_count)
	prev_points.resize(p_point_count)
	heights.resize(p_point_count)
	segment_length = rest_length / float(p_point_count - 1)


func point_count() -> int:
	return points.size()


func segment_count() -> int:
	return points.size() - 1


## Lays the rope evenly along a polyline. The rope's length becomes the path's length,
## so levels define rope length by drawing the starting shape.
static func along_path(p_color: Color, path: PackedVector2Array, p_point_count: int, p_thickness: float) -> Rope:
	var total: float = 0.0
	for k in path.size() - 1:
		total += path[k].distance_to(path[k + 1])
	var rope: Rope = Rope.new(p_color, total, p_point_count, p_thickness)
	var seg: int = 0
	var seg_start: float = 0.0
	for i in p_point_count:
		var d: float = rope.segment_length * float(i)
		while seg < path.size() - 2 and d > seg_start + path[seg].distance_to(path[seg + 1]):
			seg_start += path[seg].distance_to(path[seg + 1])
			seg += 1
		var seg_len: float = path[seg].distance_to(path[seg + 1])
		var t: float = clampf((d - seg_start) / seg_len, 0.0, 1.0) if seg_len > 0.0 else 0.0
		var p: Vector2 = path[seg].lerp(path[seg + 1], t)
		rope.points[i] = p
		rope.prev_points[i] = p
		rope.heights[i] = 0.0
	return rope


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


## Verlet step for free points. Top-down board: no gravity.
func integrate(damping: float) -> void:
	for i in points.size():
		if inv_mass(i) == 0.0:
			continue
		var p: Vector2 = points[i]
		var vel: Vector2 = (p - prev_points[i]) * damping
		prev_points[i] = p
		points[i] = p + vel


func apply_pin_constraints() -> void:
	if pin_start != null:
		points[0] = pin_start.position
		prev_points[0] = pin_start.position
	if pin_end != null:
		var last: int = points.size() - 1
		points[last] = pin_end.position
		prev_points[last] = pin_end.position


## Keeps neighbouring points at segment_length. Rigid: ropes never stretch.
func apply_distance_constraints() -> void:
	for i in points.size() - 1:
		var a: Vector2 = points[i]
		var b: Vector2 = points[i + 1]
		var delta: Vector2 = b - a
		var dist: float = delta.length()
		if dist < 0.0001:
			continue
		var wa: float = inv_mass(i)
		var wb: float = inv_mass(i + 1)
		var w: float = wa + wb
		if w == 0.0:
			continue
		var corr: Vector2 = delta * ((dist - segment_length) / (dist * w))
		points[i] = a + corr * wa
		points[i + 1] = b - corr * wb


## Current polyline length divided by rest length (1.0 = exact).
func stretch_ratio() -> float:
	var total: float = 0.0
	for i in points.size() - 1:
		total += points[i].distance_to(points[i + 1])
	return total / rest_length


func max_speed() -> float:
	var best: float = 0.0
	for i in points.size():
		best = maxf(best, points[i].distance_squared_to(prev_points[i]))
	return sqrt(best)


## Point index of a pin's end of this rope, or -1.
func end_index_of(pin: Pin) -> int:
	if pin == pin_start:
		return 0
	if pin == pin_end:
		return points.size() - 1
	return -1


func save_state() -> void:
	_saved_points = points
	_saved_prev = prev_points


func restore_state() -> void:
	points = _saved_points
	prev_points = _saved_prev
