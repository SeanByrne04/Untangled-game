class_name RopeWorld
extends Node2D
## Rope simulation and rope rendering. Verlet ropes with fixed length,
## rope-rope collision, explicit crossings with over/under, and the lift rule.
## See .claude/skills/rope-physics/SKILL.md.

const ITERATIONS: int = 10
const DAMPING: float = 0.98
## Fraction of a rope (from the held end) that is lifted while its pin is held.
const LIFT_FRACTION: float = 0.3
## The held pin can't pull its rope longer than this (rope pulls taut instead).
const MAX_STRETCH: float = 1.04
## Max distance a held pin moves per physics step (px). Keeps the solver stable on fast flicks.
const MAX_PIN_STEP: float = 45.0
## A crossing may slide this many segments per step and still be the same crossing.
const CROSSING_TRACK_RANGE: int = 2
## Segments this close (in index) to a crossing don't collide - they're meant to overlap there.
const COLLISION_SKIP_RANGE: int = 2
## How much a top rope is carried along when the rope under it moves (0..1).
const CROSSING_FRICTION: float = 0.5
const COLLISION_STIFFNESS: float = 0.8
## Max point speed (px/step) below which the board counts as settled.
const SETTLE_SPEED: float = 0.25

var ropes: Array[Rope] = []
var pins: Array[Pin] = []
var crossings: Array[Crossing] = []
## Area every rope point and pin is kept inside.
var bounds: Rect2 = Rect2(0, 0, 720, 1280)
var held_pin: Pin

var _top_counter: float = 10.0
# Reused per-step buffers (avoid per-frame allocation).
var _hit_i: PackedInt32Array = PackedInt32Array()
var _hit_j: PackedInt32Array = PackedInt32Array()
var _hit_p: PackedVector2Array = PackedVector2Array()
var _hit_claimed: PackedByteArray = PackedByteArray()
var _friction_mid: PackedVector2Array = PackedVector2Array()
var _draw_buf: PackedVector2Array = PackedVector2Array()
# Closest-point results from _closest_segment_params.
var _cs: float = 0.0
var _ct: float = 0.0


func clear() -> void:
	for pin in pins:
		pin.queue_free()
	ropes.clear()
	pins.clear()
	crossings.clear()
	held_pin = null
	_top_counter = 10.0


func add_rope(rope: Rope, start_pin: Pin, end_pin: Pin) -> void:
	rope.pin_start = start_pin
	rope.pin_end = end_pin
	start_pin.rope = rope
	end_pin.rope = rope
	start_pin.color = rope.color
	end_pin.color = rope.color
	start_pin.position = rope.points[0]
	end_pin.position = rope.points[rope.point_count() - 1]
	ropes.append(rope)
	pins.append(start_pin)
	pins.append(end_pin)
	add_child(start_pin)
	add_child(end_pin)


## Builds the crossing list from the current geometry; tops come from point heights.
## Call once after a level is laid out.
func detect_initial_crossings() -> void:
	crossings.clear()
	_update_crossings()


func other_pin(pin: Pin) -> Pin:
	return pin.rope.pin_end if pin == pin.rope.pin_start else pin.rope.pin_start


# --- Lift rule -------------------------------------------------------------

func grab(pin: Pin) -> void:
	if held_pin != null or not pin.can_grab():
		return
	held_pin = pin
	pin.on_grab()
	var rope: Rope = pin.rope
	var lift_count: int = _lift_point_count(rope)
	var from_start: bool = rope.end_index_of(pin) == 0
	var last: int = rope.point_count() - 1
	for k in lift_count:
		var idx: int = k if from_start else last - k
		rope.heights[idx] = Rope.LIFT_HEIGHT
	# The lifted part goes over everything it currently crosses.
	for c in crossings:
		if c.rope_a != rope and c.rope_b != rope:
			continue
		if rope.is_segment_lifted(c.segment_of(rope)):
			c.top = rope
	_raise_draw_order(rope)


func release() -> void:
	var pin: Pin = held_pin
	if pin == null:
		return
	held_pin = null
	pin.on_release()
	# Lay the lifted part down on top of everything.
	_top_counter += 1.0
	var rope: Rope = pin.rope
	for i in rope.point_count():
		if rope.is_lifted(i):
			rope.heights[i] = _top_counter
	pin.queue_redraw()


func _lift_point_count(rope: Rope) -> int:
	return maxi(2, int(round(rope.point_count() * LIFT_FRACTION)))


func _raise_draw_order(rope: Rope) -> void:
	_top_counter += 1.0
	rope.base_height = _top_counter


# --- Step ------------------------------------------------------------------

func step(delta: float) -> void:
	for pin in pins:
		pin.physics_step(delta)
	var old_pin_pos: Vector2 = Vector2.ZERO
	if held_pin != null:
		old_pin_pos = held_pin.position
		_move_held_pin()

	_store_friction_midpoints()
	for rope in ropes:
		rope.integrate(DAMPING)
	for _iter in ITERATIONS:
		for rope in ropes:
			rope.apply_distance_constraints()
			rope.apply_pin_constraints()
		_solve_collisions()
		_clamp_to_bounds()
	for rope in ropes:
		rope.apply_pin_constraints()
	_apply_crossing_friction()

	# Fixed length: if the finger pulled the rope past its length, the pin stays put.
	# The solve above has still pushed whatever the rope is caught on, so a taut
	# rope drags its tangle along instead of stretching.
	if held_pin != null and held_pin.rope.stretch_ratio() > MAX_STRETCH:
		held_pin.position = old_pin_pos
		held_pin.rope.apply_pin_constraints()

	_update_crossings()
	queue_redraw()


func _move_held_pin() -> void:
	var pin: Pin = held_pin
	var target: Vector2 = pin.position + (pin.drag_target - pin.position).limit_length(MAX_PIN_STEP)
	# Can never be farther from the other pin than the rope is long.
	var anchor: Vector2 = other_pin(pin).position
	var reach: float = pin.rope.rest_length * 0.995
	var off: Vector2 = target - anchor
	if off.length() > reach:
		target = anchor + off.normalized() * reach
	pin.position = _clamp_point(target, 0.0)


func is_settled() -> bool:
	if held_pin != null:
		return false
	for rope in ropes:
		if rope.max_speed() > SETTLE_SPEED:
			return false
	return true


func max_point_speed() -> float:
	var best: float = 0.0
	for rope in ropes:
		best = maxf(best, rope.max_speed())
	return best


# --- Bounds ----------------------------------------------------------------

func _clamp_point(p: Vector2, margin: float) -> Vector2:
	return Vector2(
		clampf(p.x, bounds.position.x + margin, bounds.end.x - margin),
		clampf(p.y, bounds.position.y + margin, bounds.end.y - margin))


func _clamp_to_bounds() -> void:
	for rope in ropes:
		var m: float = rope.thickness * 0.5
		for i in rope.point_count():
			if rope.inv_mass(i) > 0.0:
				rope.points[i] = _clamp_point(rope.points[i], m)


# --- Collision -------------------------------------------------------------

func _solve_collisions() -> void:
	for ai in ropes.size():
		for bi in range(ai + 1, ropes.size()):
			_collide_pair(ropes[ai], ropes[bi])


func _collide_pair(a: Rope, b: Rope) -> void:
	var min_d: float = (a.thickness + b.thickness) * 0.5
	var reach: float = min_d + a.segment_length + b.segment_length
	for i in a.segment_count():
		if a.is_segment_lifted(i):
			continue
		for j in b.segment_count():
			if b.is_segment_lifted(j):
				continue
			var a0: Vector2 = a.points[i]
			var b0: Vector2 = b.points[j]
			if absf(a0.x - b0.x) > reach or absf(a0.y - b0.y) > reach:
				continue
			# Ropes at a crossing overlap on purpose - they're at different heights there.
			if _near_crossing(a, i, b, j):
				continue
			var a1: Vector2 = a.points[i + 1]
			var b1: Vector2 = b.points[j + 1]
			_closest_segment_params(a0, a1, b0, b1)
			var s: float = _cs
			var t: float = _ct
			var pa: Vector2 = a0.lerp(a1, s)
			var pb: Vector2 = b0.lerp(b1, t)
			var n: Vector2 = pa - pb
			var d: float = n.length()
			if d >= min_d:
				continue
			if d < 0.0001:
				# Exactly touching: push along b's normal, toward where a was last step.
				n = (b1 - b0).orthogonal().normalized()
				var prev_mid: Vector2 = (a.prev_points[i] + a.prev_points[i + 1]) * 0.5
				if n.dot(prev_mid - pb) < 0.0:
					n = -n
			else:
				n /= d
			var wa0: float = a.inv_mass(i) * (1.0 - s)
			var wa1: float = a.inv_mass(i + 1) * s
			var wb0: float = b.inv_mass(j) * (1.0 - t)
			var wb1: float = b.inv_mass(j + 1) * t
			var denom: float = (wa0 * (1.0 - s) + wa1 * s + wb0 * (1.0 - t) + wb1 * t)
			if denom <= 0.0:
				continue
			var k: float = (min_d - d) * COLLISION_STIFFNESS / denom
			a.points[i] = a0 + n * (k * wa0)
			a.points[i + 1] = a1 + n * (k * wa1)
			b.points[j] = b0 - n * (k * wb0)
			b.points[j + 1] = b1 - n * (k * wb1)


func _near_crossing(a: Rope, i: int, b: Rope, j: int) -> bool:
	for c in crossings:
		if c.rope_a == a and c.rope_b == b:
			if absi(c.seg_a - i) <= COLLISION_SKIP_RANGE and absi(c.seg_b - j) <= COLLISION_SKIP_RANGE:
				return true
		elif c.rope_a == b and c.rope_b == a:
			if absi(c.seg_a - j) <= COLLISION_SKIP_RANGE and absi(c.seg_b - i) <= COLLISION_SKIP_RANGE:
				return true
	return false


## Closest points between segments p1-q1 and p2-q2 (Ericson, RTCD 5.1.9).
## Writes the parameters to _cs (on segment 1) and _ct (on segment 2).
func _closest_segment_params(p1: Vector2, q1: Vector2, p2: Vector2, q2: Vector2) -> void:
	var d1: Vector2 = q1 - p1
	var d2: Vector2 = q2 - p2
	var r: Vector2 = p1 - p2
	var a: float = d1.dot(d1)
	var e: float = d2.dot(d2)
	var f: float = d2.dot(r)
	var s: float = 0.0
	var t: float = 0.0
	if a <= 0.0001 and e <= 0.0001:
		_cs = 0.0
		_ct = 0.0
		return
	if a <= 0.0001:
		t = clampf(f / e, 0.0, 1.0)
	else:
		var c: float = d1.dot(r)
		if e <= 0.0001:
			s = clampf(-c / a, 0.0, 1.0)
		else:
			var b: float = d1.dot(d2)
			var denom: float = a * e - b * b
			if denom != 0.0:
				s = clampf((b * f - c * e) / denom, 0.0, 1.0)
			t = (b * s + f) / e
			if t < 0.0:
				t = 0.0
				s = clampf(-c / a, 0.0, 1.0)
			elif t > 1.0:
				t = 1.0
				s = clampf((b - c) / a, 0.0, 1.0)
	_cs = s
	_ct = t


# --- Crossings -------------------------------------------------------------

func _update_crossings() -> void:
	for ai in ropes.size():
		for bi in range(ai + 1, ropes.size()):
			_update_pair_crossings(ropes[ai], ropes[bi])


func _update_pair_crossings(a: Rope, b: Rope) -> void:
	# 1. Every place the two ropes intersect right now.
	_hit_i.resize(0)
	_hit_j.resize(0)
	_hit_p.resize(0)
	for i in a.segment_count():
		var a0: Vector2 = a.points[i]
		var a1: Vector2 = a.points[i + 1]
		for j in b.segment_count():
			var hit: Variant = Geometry2D.segment_intersects_segment(a0, a1, b.points[j], b.points[j + 1])
			if hit != null:
				_hit_i.append(i)
				_hit_j.append(j)
				_hit_p.append(hit)
	_hit_claimed.resize(_hit_i.size())
	_hit_claimed.fill(0)

	# 2. Existing crossings follow the nearest intersection; they vanish when there is none.
	var idx: int = crossings.size() - 1
	while idx >= 0:
		var c: Crossing = crossings[idx]
		var ci: int = -1
		var cj: int = -1
		if c.rope_a == a and c.rope_b == b:
			ci = c.seg_a
			cj = c.seg_b
		elif c.rope_a == b and c.rope_b == a:
			ci = c.seg_b
			cj = c.seg_a
		if ci >= 0:
			var best: int = -1
			var best_score: int = 1 << 30
			for h in _hit_i.size():
				if _hit_claimed[h] != 0:
					continue
				var di: int = absi(_hit_i[h] - ci)
				var dj: int = absi(_hit_j[h] - cj)
				if di > CROSSING_TRACK_RANGE or dj > CROSSING_TRACK_RANGE:
					continue
				if di + dj < best_score:
					best_score = di + dj
					best = h
			if best < 0:
				crossings.remove_at(idx)
			else:
				_hit_claimed[best] = 1
				if c.rope_a == a:
					c.seg_a = _hit_i[best]
					c.seg_b = _hit_j[best]
				else:
					c.seg_a = _hit_j[best]
					c.seg_b = _hit_i[best]
				c.point = _hit_p[best]
		idx -= 1

	# 3. Intersections nobody tracks are new crossings.
	for h in _hit_i.size():
		if _hit_claimed[h] != 0:
			continue
		var i: int = _hit_i[h]
		var j: int = _hit_j[h]
		crossings.append(Crossing.new(a, i, b, j, _decide_top(a, i, b, j), _hit_p[h]))


func _decide_top(a: Rope, i: int, b: Rope, j: int) -> Rope:
	var ha: float = maxf(a.heights[i], a.heights[i + 1])
	var hb: float = maxf(b.heights[j], b.heights[j + 1])
	if ha > hb:
		return a
	if hb > ha:
		return b
	return a if a.base_height >= b.base_height else b


## The rope underneath drags the rope lying on it (skipped where the top is lifted).
func _store_friction_midpoints() -> void:
	_friction_mid.resize(crossings.size())
	for k in crossings.size():
		var c: Crossing = crossings[k]
		var bot: Rope = c.bottom()
		var s: int = c.bottom_segment()
		_friction_mid[k] = (bot.points[s] + bot.points[s + 1]) * 0.5


func _apply_crossing_friction() -> void:
	for k in mini(crossings.size(), _friction_mid.size()):
		var c: Crossing = crossings[k]
		var top: Rope = c.top
		var ts: int = c.top_segment()
		if top.is_segment_lifted(ts):
			continue
		var bot: Rope = c.bottom()
		var bs: int = c.bottom_segment()
		var moved: Vector2 = (bot.points[bs] + bot.points[bs + 1]) * 0.5 - _friction_mid[k]
		if moved.length_squared() < 0.0001:
			continue
		var push: Vector2 = moved * CROSSING_FRICTION
		for p: int in range(ts, ts + 2):
			if top.inv_mass(p) > 0.0:
				top.points[p] = top.points[p] + push
				top.prev_points[p] = top.prev_points[p] + push


# --- Drawing ---------------------------------------------------------------

func _draw() -> void:
	var order: Array[Rope] = ropes.duplicate()
	order.sort_custom(func(x: Rope, y: Rope) -> bool: return x.base_height < y.base_height)
	# 1. Ropes lying on the board, lowest first.
	for rope in order:
		_draw_rope_range(rope, 0, rope.point_count() - 1, false)
	# 2. At each crossing, redraw the top rope over the bottom one.
	for c in crossings:
		var ts: int = c.top_segment()
		if c.top.is_segment_lifted(ts):
			continue
		# Outline over a short range, fill one segment wider so the outline's cut ends
		# land on the rope's own outline instead of showing as seams.
		var last_pt: int = c.top.point_count() - 1
		_draw_rope_range(c.top, maxi(ts - 1, 0), mini(ts + 2, last_pt), false, maxi(ts - 2, 0), mini(ts + 3, last_pt))
	# 3. Lifted parts float above everything, with a shadow.
	for rope in order:
		var first: int = -1
		var last: int = -1
		for i in rope.point_count():
			if rope.is_lifted(i):
				if first < 0:
					first = i
				last = i
		if first >= 0:
			_draw_rope_range(rope, maxi(first - 1, 0), mini(last + 1, rope.point_count() - 1), true)


## Draws points from..to of a rope. fill_from/fill_to (if >= 0) widen the fill pass only.
func _draw_rope_range(rope: Rope, from: int, to: int, lifted: bool, fill_from: int = -1, fill_to: int = -1) -> void:
	var count: int = to - from + 1
	if count < 2:
		return
	_fill_buffer(rope, from, to)
	var w: float = rope.thickness
	if lifted:
		var shadow_off: Vector2 = Vector2(6, 10)
		var shadow: Color = Color(0, 0, 0, 0.18)
		for k in count:
			_draw_buf[k] += shadow_off
		draw_polyline(_draw_buf, shadow, w, true)
		for k in count:
			_draw_buf[k] -= shadow_off
	var outline: Color = rope.color.darkened(0.4)
	draw_polyline(_draw_buf, outline, w + 5.0, true)
	for k in count:
		draw_circle(_draw_buf[k], (w + 5.0) * 0.5, outline)
	var fill: Color = rope.color.lightened(0.15) if lifted else rope.color
	if fill_from >= 0:
		_fill_buffer(rope, fill_from, fill_to)
	draw_polyline(_draw_buf, fill, w, true)
	for k in _draw_buf.size():
		draw_circle(_draw_buf[k], w * 0.5, fill)


func _fill_buffer(rope: Rope, from: int, to: int) -> void:
	_draw_buf.resize(to - from + 1)
	for k in _draw_buf.size():
		_draw_buf[k] = rope.points[from + k]
