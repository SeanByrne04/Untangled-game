class_name RopeWorld
extends Node2D
## Rope simulation and rope rendering. Position-based ropes with fixed length, bending
## resistance, rope-rope collision and persistent crossings with over/under.
## Crossings never flip. Only the held pin travels over ropes; a crossing it makes
## has the dragged rope on top. A crossing is removed only when it slides off a rope end,
## or when the held end is threaded back under the rope it was trapped under (UnderPass).
## See .claude/skills/rope-physics/SKILL.md.
##
## All rope points live in flat arrays here (_pos, _prev, ...); each Rope knows where its
## points start (`first`). Ropes get a copy of their points after every step.

const SUBSTEPS: int = 3
const ITERATIONS: int = 8
## Velocity kept per frame (applied per substep as DAMPING^(1/SUBSTEPS)).
const DAMPING: float = 0.98
## Bending: max turn per joint (degrees), so ropes curve instead of folding into kinks.
const MAX_BEND_DEGREES: float = 36.0
const BEND_STIFFNESS: float = 0.5
## After each substep the bend limit is enforced hard (stiffness 1) for this many passes,
## so a fast whip can never leave a folded corner. Slight length error is fixed next substep.
const CURVATURE_PASSES: int = 2
## Points lifted at the held end (the pin's point and its neighbour), so the pin
## and the 1-2 segments touching it can pass over other ropes.
const LIFT_POINTS: int = 2
## The held pin can't pull its rope longer than this (rope pulls taut instead).
const MAX_STRETCH: float = 1.04
## Held pin smoothing: fraction of the way to the finger per substep, and max px per substep.
const PIN_FOLLOW: float = 0.5
const MAX_PIN_STEP: float = 9.0
## A crossing may slide this many segments per step (beyond the overlap zone) and stay the same crossing.
const CROSSING_TRACK_EXTRA: int = 4
## How hard a crossing pulls two ropes back together if they start to separate mid-rope.
const CROSSING_STIFFNESS: float = 1.0
## How much a top rope is carried along when the rope under it moves (0..1).
const CROSSING_FRICTION: float = 0.5
const COLLISION_STIFFNESS: float = 0.6
## Extra gap kept between ropes (px) so resting ropes don't buzz against each other.
const COLLISION_MARGIN: float = 1.0
## Board friction: points slower than this (px per substep) lose most of their speed,
## so ropes come to rest quickly instead of crawling.
const BOARD_FRICTION_SPEED: float = 0.4
const BOARD_FRICTION: float = 0.6
## Max point speed (px per frame) below which the board counts as settled.
const SETTLE_SPEED: float = 0.25
## Below this speed (px per frame) for SLEEP_FRAMES frames, the simulation sleeps.
const SLEEP_SPEED: float = 0.05
const SLEEP_FRAMES: int = 30
## Broad-phase grid cell (px). Must exceed the largest collision reach.
const GRID_CELL: float = 48.0

var ropes: Array[Rope] = []
var pins: Array[Pin] = []
var crossings: Array[Crossing] = []
## Slack loops sliding out under a rope after a threaded pull (see UnderPass).
var under_passes: Array[UnderPass] = []
## Area every rope point and pin is kept inside.
var bounds: Rect2 = Rect2(0, 0, 720, 1280)
var held_pin: Pin
## A released pin easing into a slot (moves like a held pin, but isn't lifted).
var gliding_pin: Pin
var _glide_target: Vector2 = Vector2.ZERO
var asleep: bool = false
## Microseconds the last step() took (debug overlay).
var last_step_usec: int = 0

# Flat simulation state, all ropes back to back.
var _pos: PackedVector2Array = PackedVector2Array()
var _prev: PackedVector2Array = PackedVector2Array()
var _height: PackedFloat32Array = PackedFloat32Array()
var _inv: PackedFloat32Array = PackedFloat32Array()
var _rope_of: PackedInt32Array = PackedInt32Array()
var _saved_pos: PackedVector2Array = PackedVector2Array()
var _saved_prev: PackedVector2Array = PackedVector2Array()
var _quiet_frames: int = 0

# Broad phase: segment p = points p..p+1 (same rope). Linked lists per grid cell.
var _grid_w: int = 1
var _grid_h: int = 1
var _cell_head: PackedInt32Array = PackedInt32Array()
var _cell_next: PackedInt32Array = PackedInt32Array()
## Candidate segment pairs (p, q), rope of p < rope of q. All of them, and the ones that collide.
var _cand: PackedInt32Array = PackedInt32Array()
var _coll: PackedInt32Array = PackedInt32Array()

# Crossing update buffers (indices are local segment indices of the pair's ropes a, b).
var _hit_i: PackedInt32Array = PackedInt32Array()
var _hit_j: PackedInt32Array = PackedInt32Array()
var _hit_p: PackedVector2Array = PackedVector2Array()
var _hit_claimed: PackedByteArray = PackedByteArray()
var _all_hit_p: PackedInt32Array = PackedInt32Array()
var _all_hit_q: PackedInt32Array = PackedInt32Array()
var _all_hit_pt: PackedVector2Array = PackedVector2Array()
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
	under_passes.clear()
	held_pin = null
	gliding_pin = null
	_pos.resize(0)
	_prev.resize(0)
	_height.resize(0)
	_inv.resize(0)
	_rope_of.resize(0)
	wake()


func add_rope(rope: Rope, start_pin: Pin, end_pin: Pin) -> void:
	rope.pin_start = start_pin
	rope.pin_end = end_pin
	start_pin.rope = rope
	end_pin.rope = rope
	start_pin.color = rope.color
	end_pin.color = rope.color
	start_pin.position = rope.points[0]
	end_pin.position = rope.points[rope.point_count() - 1]
	rope.first = _pos.size()
	var ri: int = ropes.size()
	ropes.append(rope)
	pins.append(start_pin)
	pins.append(end_pin)
	add_child(start_pin)
	add_child(end_pin)
	for i in rope.point_count():
		_pos.append(rope.points[i])
		_prev.append(rope.points[i])
		_height.append(rope.heights[i])
		_inv.append(rope.inv_mass(i))
		_rope_of.append(ri)
	_cell_next.resize(_pos.size())
	wake()


## Builds the crossing list from the current geometry; tops come from point heights.
## Call once after a level is laid out.
func detect_initial_crossings() -> void:
	crossings.clear()
	_build_candidates()
	_update_crossings()


func other_pin(pin: Pin) -> Pin:
	return pin.rope.pin_end if pin == pin.rope.pin_start else pin.rope.pin_start


func wake() -> void:
	asleep = false
	_quiet_frames = 0


## Eases a released pin to `target` (e.g. into a slot) over the next frames instead of
## teleporting it, so its rope can't be yanked through other ropes.
func glide_pin(pin: Pin, target: Vector2) -> void:
	gliding_pin = pin
	_glide_target = target
	wake()


# --- Held pin --------------------------------------------------------------

func grab(pin: Pin) -> void:
	if held_pin != null or not pin.can_grab():
		return
	held_pin = pin
	if gliding_pin == pin:
		gliding_pin = null
	pin.on_grab()
	# Only the pin's end is lifted. Existing crossings and draw order stay as they are.
	var rope: Rope = pin.rope
	var from_start: bool = rope.end_index_of(pin) == 0
	var last: int = rope.point_count() - 1
	for k in mini(LIFT_POINTS, rope.point_count()):
		_set_height(rope, k if from_start else last - k, Rope.LIFT_HEIGHT)
	wake()


func release() -> void:
	var pin: Pin = held_pin
	if pin == null:
		return
	held_pin = null
	pin.on_release()
	# Put the end back down. Crossings it made while lifted keep it on top.
	var rope: Rope = pin.rope
	for i in rope.point_count():
		if rope.is_lifted(i):
			_set_height(rope, i, rope.base_height)
	pin.queue_redraw()
	wake()


func _set_height(rope: Rope, i: int, h: float) -> void:
	rope.heights[i] = h
	_height[rope.first + i] = h


# --- Step ------------------------------------------------------------------

func step(delta: float) -> void:
	if asleep and held_pin == null and gliding_pin == null:
		return
	var t0: int = Time.get_ticks_usec()
	for pin in pins:
		pin.physics_step(delta)
	var damping: float = pow(DAMPING, 1.0 / float(SUBSTEPS))
	for _s in SUBSTEPS:
		_build_candidates()
		var mover: Pin = held_pin if held_pin != null else gliding_pin
		if mover == null:
			_substep(damping)
			continue
		# Fixed length: if moving the pin would overstretch its rope, undo the substep and
		# try a shorter move (half, then none). Whatever the rope is caught on still gets
		# pushed, so a taut rope drags its tangle instead of stretching or cutting through.
		var old_pin_pos: Vector2 = mover.position
		var target: Vector2 = _pin_target(mover, mover.drag_target if mover == held_pin else _glide_target)
		_saved_pos = _pos
		_saved_prev = _prev
		var blocked: bool = false
		for attempt in 3:
			mover.position = old_pin_pos.lerp(target, 1.0 - 0.5 * float(attempt))
			_substep(damping)
			if _stretch(mover.rope) <= MAX_STRETCH:
				break
			if attempt == 2:
				blocked = true
				break
			_pos = _saved_pos
			_prev = _saved_prev
		if mover == gliding_pin:
			if mover.position.distance_to(_glide_target) < 0.5:
				mover.position = _glide_target
				gliding_pin = null
			elif blocked:
				# The rope is too taut to reach the slot: give up, the pin stays out of it.
				_cancel_glide()
	_build_candidates()
	_update_crossings()
	_sync_ropes()
	_update_sleep()
	last_step_usec = Time.get_ticks_usec() - t0
	queue_redraw()


func _cancel_glide() -> void:
	var pin: Pin = gliding_pin
	gliding_pin = null
	if pin.slot != null:
		pin.slot.occupant = null
		pin.slot = null


func _substep(damping: float) -> void:
	_store_friction_midpoints()
	_integrate(damping)
	_apply_pins()
	for iter in ITERATIONS:
		_solve_distance(iter % 2 == 1)
		_solve_tethers()
		_solve_bending(BEND_STIFFNESS)
		_solve_collisions()
		_enforce_crossings()
	for _k in CURVATURE_PASSES:
		_solve_bending(1.0)
		_solve_distance(_k % 2 == 1)
	_clamp_to_bounds()
	_apply_crossing_friction()


## Where a moving pin goes this substep: eased toward `goal`, at most MAX_PIN_STEP,
## never farther from its other pin than the rope is long, and inside the board.
func _pin_target(pin: Pin, goal: Vector2) -> Vector2:
	var move: Vector2 = (goal - pin.position) * PIN_FOLLOW
	var target: Vector2 = pin.position + move.limit_length(MAX_PIN_STEP)
	var anchor: Vector2 = other_pin(pin).position
	var reach: float = pin.rope.rest_length * 0.995
	var off: Vector2 = target - anchor
	if off.length() > reach:
		target = anchor + off.normalized() * reach
	return _clamp_point(target, 0.0)


func _integrate(damping: float) -> void:
	for p in _pos.size():
		if _inv[p] == 0.0:
			continue
		var cur: Vector2 = _pos[p]
		var vel: Vector2 = (cur - _prev[p]) * damping
		if vel.length_squared() < BOARD_FRICTION_SPEED * BOARD_FRICTION_SPEED:
			vel *= 1.0 - BOARD_FRICTION
		_prev[p] = cur
		_pos[p] = cur + vel


## Rope ends sit exactly on their pins (pins have inverse mass 0, so nothing else moves them).
func _apply_pins() -> void:
	for rope in ropes:
		var last: int = rope.first + rope.point_count() - 1
		_pos[rope.first] = rope.pin_start.position
		_prev[rope.first] = rope.pin_start.position
		_pos[last] = rope.pin_end.position
		_prev[last] = rope.pin_end.position


## Neighbouring points stay segment_length apart. Rigid: ropes never stretch.
## Sweeps alternate direction so corrections from either pin travel the rope equally fast.
func _solve_distance(backward: bool) -> void:
	for rope in ropes:
		var seg: float = rope.segment_length
		var n: int = rope.point_count() - 1
		for k in n:
			var p: int = rope.first + (n - 1 - k if backward else k)
			var a: Vector2 = _pos[p]
			var b: Vector2 = _pos[p + 1]
			var delta: Vector2 = b - a
			var dist: float = delta.length()
			if dist < 0.0001:
				continue
			var wa: float = _inv[p]
			var wb: float = _inv[p + 1]
			var w: float = wa + wb
			if w == 0.0:
				continue
			var corr: Vector2 = delta * ((dist - seg) / (dist * w))
			_pos[p] = a + corr * wa
			_pos[p + 1] = b - corr * wb


## Tethers (long-range attachments): a point can never be farther from either pin than
## its distance along the rope. One-sided, so they only stop stretching - slack curves are
## untouched. Keeps long ropes from going stretchy when pulled hard.
func _solve_tethers() -> void:
	for rope in ropes:
		var seg: float = rope.segment_length
		var last: int = rope.point_count() - 1
		var a: Vector2 = _pos[rope.first]
		var b: Vector2 = _pos[rope.first + last]
		# Never tether to a pin that is moving (held or gliding): yanking points straight
		# at a fast-moving pin folds the rope next to it into kinks.
		var use_a: bool = not _pin_is_moving(rope.pin_start)
		var use_b: bool = not _pin_is_moving(rope.pin_end)
		for i in range(1, last):
			var p: int = rope.first + i
			var x: Vector2 = _pos[p]
			if use_a:
				var max_a: float = seg * float(i)
				var off_a: Vector2 = x - a
				if off_a.length_squared() > max_a * max_a:
					x = a + off_a.normalized() * max_a
			if use_b:
				var max_b: float = seg * float(last - i)
				var off_b: Vector2 = x - b
				if off_b.length_squared() > max_b * max_b:
					x = b + off_b.normalized() * max_b
			_pos[p] = x


func _pin_is_moving(pin: Pin) -> bool:
	return pin == held_pin or pin == gliding_pin


## Bending: each joint may turn at most MAX_BEND_DEGREES. Measured as how far the middle
## point sags off the midpoint of its neighbours; too much sag pulls the middle point toward
## that midpoint (and the neighbours slightly the other way). One-sided, so gentle curves
## are left alone and a rope at rest is never straightened.
func _solve_bending(stiffness: float) -> void:
	var sag_ratio: float = sin(deg_to_rad(MAX_BEND_DEGREES) * 0.5)
	for rope in ropes:
		var max_sag: float = rope.segment_length * sag_ratio
		for p in range(rope.first + 1, rope.first + rope.point_count() - 1):
			var a: Vector2 = _pos[p - 1]
			var b: Vector2 = _pos[p]
			var c: Vector2 = _pos[p + 1]
			var h: Vector2 = b - (a + c) * 0.5
			var sag: float = h.length()
			if sag <= max_sag:
				continue
			var wa: float = _inv[p - 1]
			var wb: float = _inv[p]
			var wc: float = _inv[p + 1]
			var denom: float = wb + 0.25 * (wa + wc)
			if denom == 0.0:
				continue
			var n: Vector2 = h / sag
			var lam: float = (sag - max_sag) / denom * stiffness
			_pos[p - 1] = a + n * (0.5 * wa * lam)
			_pos[p] = b - n * (wb * lam)
			_pos[p + 1] = c + n * (0.5 * wc * lam)
		# Spacing: points two apart can't come closer than the bend limit allows. Covers
		# near-180 degree hairpins, where the sag direction above is meaningless.
		var min_d: float = 2.0 * rope.segment_length * cos(deg_to_rad(MAX_BEND_DEGREES) * 0.5)
		for p in range(rope.first, rope.first + rope.point_count() - 2):
			var a2: Vector2 = _pos[p]
			var c2: Vector2 = _pos[p + 2]
			var delta: Vector2 = c2 - a2
			var dist: float = delta.length()
			if dist >= min_d or dist < 0.0001:
				continue
			var w: float = _inv[p] + _inv[p + 2]
			if w == 0.0:
				continue
			var corr: Vector2 = delta * ((dist - min_d) / (dist * w) * stiffness)
			_pos[p] = a2 + corr * _inv[p]
			_pos[p + 2] = c2 - corr * _inv[p + 2]


func _update_sleep() -> void:
	if held_pin != null or gliding_pin != null:
		_quiet_frames = 0
		return
	if max_point_speed() < SLEEP_SPEED:
		_quiet_frames += 1
		if _quiet_frames >= SLEEP_FRAMES:
			asleep = true
	else:
		_quiet_frames = 0


## Copies the flat simulation state into each rope (for drawing, debug and tests).
func _sync_ropes() -> void:
	for rope in ropes:
		rope.points = _pos.slice(rope.first, rope.first + rope.point_count())


func is_settled() -> bool:
	if held_pin != null or gliding_pin != null:
		return false
	return asleep or max_point_speed() < SETTLE_SPEED


## Largest point movement over the last substep, scaled to px per frame.
func max_point_speed() -> float:
	var best: float = 0.0
	for p in _pos.size():
		best = maxf(best, _pos[p].distance_squared_to(_prev[p]))
	return sqrt(best) * float(SUBSTEPS)


func _stretch(rope: Rope) -> float:
	var total: float = 0.0
	for p in range(rope.first, rope.first + rope.point_count() - 1):
		total += _pos[p].distance_to(_pos[p + 1])
	return total / rope.rest_length


func _pt(rope: Rope, i: int) -> Vector2:
	return _pos[rope.first + i]


# --- Bounds ----------------------------------------------------------------

func _clamp_point(p: Vector2, margin: float) -> Vector2:
	return Vector2(
		clampf(p.x, bounds.position.x + margin, bounds.end.x - margin),
		clampf(p.y, bounds.position.y + margin, bounds.end.y - margin))


func _clamp_to_bounds() -> void:
	for rope in ropes:
		var m: float = rope.thickness * 0.5
		for p in range(rope.first, rope.first + rope.point_count()):
			if _inv[p] > 0.0:
				_pos[p] = _clamp_point(_pos[p], m)


# --- Broad phase -----------------------------------------------------------

## Bins every segment by midpoint into a grid, then lists segment pairs from different
## ropes that are close enough to collide or cross. Run once per substep.
func _build_candidates() -> void:
	_grid_w = maxi(1, ceili(bounds.size.x / GRID_CELL) + 2)
	_grid_h = maxi(1, ceili(bounds.size.y / GRID_CELL) + 2)
	_cell_head.resize(_grid_w * _grid_h)
	_cell_head.fill(-1)
	_cell_next.resize(_pos.size())
	var origin: Vector2 = bounds.position - Vector2(GRID_CELL, GRID_CELL)
	for rope in ropes:
		for p in range(rope.first, rope.first + rope.point_count() - 1):
			var cell: int = _cell_index((_pos[p] + _pos[p + 1]) * 0.5, origin)
			_cell_next[p] = _cell_head[cell]
			_cell_head[cell] = p

	_update_overlap_radii()
	_cand.resize(0)
	_coll.resize(0)
	for rope in ropes:
		var ra: int = _rope_of[rope.first]
		for p in range(rope.first, rope.first + rope.point_count() - 1):
			var mid: Vector2 = (_pos[p] + _pos[p + 1]) * 0.5
			var cx: int = clampi(floori((mid.x - origin.x) / GRID_CELL), 0, _grid_w - 1)
			var cy: int = clampi(floori((mid.y - origin.y) / GRID_CELL), 0, _grid_h - 1)
			for gy in range(maxi(cy - 1, 0), mini(cy + 2, _grid_h)):
				for gx in range(maxi(cx - 1, 0), mini(cx + 2, _grid_w)):
					var q: int = _cell_head[gy * _grid_w + gx]
					while q >= 0:
						if _rope_of[q] > ra:
							_consider_pair(rope, p, ropes[_rope_of[q]], q, mid)
						q = _cell_next[q]


func _update_overlap_radii() -> void:
	for c in crossings:
		var da: Vector2 = _pt(c.rope_a, c.seg_a + 1) - _pt(c.rope_a, c.seg_a)
		var db: Vector2 = _pt(c.rope_b, c.seg_b + 1) - _pt(c.rope_b, c.seg_b)
		var sin_angle: float = 1.0
		if da.length_squared() > 0.0001 and db.length_squared() > 0.0001:
			sin_angle = absf(da.normalized().cross(db.normalized()))
		var min_d: float = (c.rope_a.thickness + c.rope_b.thickness) * 0.5 + COLLISION_MARGIN
		var seg: float = maxf(c.rope_a.segment_length, c.rope_b.segment_length)
		c.overlap_radius = min_d / maxf(sin_angle, 0.2) + seg


## True if segments p (rope a) and q (rope b), with midpoints mid_p/mid_q, lie in the
## overlap zone of one of a/b's crossings.
func _in_crossing_overlap(a: Rope, b: Rope, mid_p: Vector2, mid_q: Vector2) -> bool:
	for c in crossings:
		if not ((c.rope_a == a and c.rope_b == b) or (c.rope_a == b and c.rope_b == a)):
			continue
		var r2: float = c.overlap_radius * c.overlap_radius
		if mid_p.distance_squared_to(c.point) < r2 and mid_q.distance_squared_to(c.point) < r2:
			return true
	return false


func _cell_index(p: Vector2, origin: Vector2) -> int:
	var cx: int = clampi(floori((p.x - origin.x) / GRID_CELL), 0, _grid_w - 1)
	var cy: int = clampi(floori((p.y - origin.y) / GRID_CELL), 0, _grid_h - 1)
	return cy * _grid_w + cx


func _consider_pair(a: Rope, p: int, b: Rope, q: int, mid_p: Vector2) -> void:
	var reach: float = (a.thickness + b.thickness) * 0.5 + COLLISION_MARGIN \
		+ (a.segment_length + b.segment_length) * 0.5 + MAX_PIN_STEP
	var mid_q: Vector2 = (_pos[q] + _pos[q + 1]) * 0.5
	if mid_p.distance_squared_to(mid_q) > reach * reach:
		return
	_cand.append(p)
	_cand.append(q)
	var i: int = p - a.first
	var j: int = q - b.first
	# Lifted segments pass over; ropes at a crossing (or a loop sliding under) overlap on purpose.
	if a.is_segment_lifted(i) or b.is_segment_lifted(j):
		return
	if _near_crossing(a, i, b, j, _overlap_range(a, b)) or _in_crossing_overlap(a, b, mid_p, mid_q):
		return
	if _under_pass_covers(a, i, b, j) != null:
		return
	_coll.append(p)
	_coll.append(q)


# --- Collision -------------------------------------------------------------

func _solve_collisions() -> void:
	var k: int = 0
	while k < _coll.size():
		var p: int = _coll[k]
		var q: int = _coll[k + 1]
		k += 2
		var a: Rope = ropes[_rope_of[p]]
		var b: Rope = ropes[_rope_of[q]]
		var min_d: float = (a.thickness + b.thickness) * 0.5 + COLLISION_MARGIN
		var a0: Vector2 = _pos[p]
		var a1: Vector2 = _pos[p + 1]
		var b0: Vector2 = _pos[q]
		var b1: Vector2 = _pos[q + 1]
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
			# Exactly touching: push along b's normal, toward where a was last substep.
			n = (b1 - b0).orthogonal().normalized()
			var prev_mid: Vector2 = (_prev[p] + _prev[p + 1]) * 0.5
			if n.dot(prev_mid - pb) < 0.0:
				n = -n
		else:
			n /= d
		var wa0: float = _inv[p] * (1.0 - s)
		var wa1: float = _inv[p + 1] * s
		var wb0: float = _inv[q] * (1.0 - t)
		var wb1: float = _inv[q + 1] * t
		var denom: float = wa0 * (1.0 - s) + wa1 * s + wb0 * (1.0 - t) + wb1 * t
		if denom <= 0.0:
			continue
		# Split between both ropes, and under-correct (stiffness < 1) so contacts don't buzz.
		var corr: float = (min_d - d) * COLLISION_STIFFNESS / denom
		_pos[p] = a0 + n * (corr * wa0)
		_pos[p + 1] = a1 + n * (corr * wa1)
		_pos[q] = b0 - n * (corr * wb0)
		_pos[q + 1] = b1 - n * (corr * wb1)


## Segments within this many indices of a crossing overlap on purpose (they don't collide).
func _overlap_range(a: Rope, b: Rope) -> int:
	var min_d: float = (a.thickness + b.thickness) * 0.5
	return maxi(2, ceili(min_d / minf(a.segment_length, b.segment_length)) + 1)


func _near_crossing(a: Rope, i: int, b: Rope, j: int, skip: int) -> bool:
	for c in crossings:
		if c.rope_a == a and c.rope_b == b:
			if absi(c.seg_a - i) <= skip and absi(c.seg_b - j) <= skip:
				return true
		elif c.rope_a == b and c.rope_b == a:
			if absi(c.seg_a - j) <= skip and absi(c.seg_b - i) <= skip:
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
	# Every intersection between different ropes, from the broad-phase candidates.
	_all_hit_p.resize(0)
	_all_hit_q.resize(0)
	_all_hit_pt.resize(0)
	var k: int = 0
	while k < _cand.size():
		var p: int = _cand[k]
		var q: int = _cand[k + 1]
		k += 2
		var hit: Variant = Geometry2D.segment_intersects_segment(_pos[p], _pos[p + 1], _pos[q], _pos[q + 1])
		if hit != null:
			_all_hit_p.append(p)
			_all_hit_q.append(q)
			_all_hit_pt.append(hit)
	for ai in ropes.size():
		for bi in range(ai + 1, ropes.size()):
			_update_pair_crossings(ropes[ai], ropes[bi])


func _update_pair_crossings(a: Rope, b: Rope) -> void:
	var overlap: int = _overlap_range(a, b)
	var track: int = overlap + CROSSING_TRACK_EXTRA
	var ai: int = _rope_of[a.first]
	var bi: int = _rope_of[b.first]
	# 1. Where these two ropes intersect right now.
	_hit_i.resize(0)
	_hit_j.resize(0)
	_hit_p.resize(0)
	for h in _all_hit_p.size():
		if _rope_of[_all_hit_p[h]] == ai and _rope_of[_all_hit_q[h]] == bi:
			_hit_i.append(_all_hit_p[h] - a.first)
			_hit_j.append(_all_hit_q[h] - b.first)
			_hit_p.append(_all_hit_pt[h])
	_hit_claimed.resize(_hit_i.size())
	_hit_claimed.fill(0)

	# 2. Existing crossings follow the nearest intersection. With none nearby they slide
	#    toward where the ropes are closest; they are removed only if that is past a rope end.
	for c in crossings:
		if c.dead or not ((c.rope_a == a and c.rope_b == b) or (c.rope_a == b and c.rope_b == a)):
			continue
		var best: int = _nearest_hit(c, a, track)
		if best < 0:
			_slide_toward_closest(c, track)
			best = _nearest_hit(c, a, track)
		if best >= 0:
			_hit_claimed[best] = 1
			if c.rope_a == a:
				c.seg_a = _hit_i[best]
				c.seg_b = _hit_j[best]
			else:
				c.seg_a = _hit_j[best]
				c.seg_b = _hit_i[best]
			c.point = _hit_p[best]
		elif _slid_off_end(c):
			c.dead = true
		# Otherwise keep it: _enforce_crossings pulls the ropes back together.
	_remove_dead_crossings()

	# 3. Intersections nobody tracks are new crossings, unless they are just the
	#    overlap zone of an existing crossing wiggling.
	for h in _hit_i.size():
		if _hit_claimed[h] != 0:
			continue
		var i: int = _hit_i[h]
		var j: int = _hit_j[h]
		if _near_crossing(a, i, b, j, overlap) or _under_pass_covers(a, i, b, j) != null:
			continue
		var trapped: Crossing = _trapping_crossing(a, i, b, j)
		if trapped != null:
			# Pulled back under the rope it was trapped under: that crossing slides off, and
			# the slack between the end and it slides out under the other rope.
			var held: Rope = held_pin.rope
			var end_seg: int = 0 if held.end_index_of(held_pin) == 0 else held.segment_count() - 1
			var to_seg: int = trapped.segment_of(held)
			to_seg += overlap if to_seg > end_seg else -overlap
			under_passes.append(UnderPass.new(held, trapped.other_rope(held), end_seg, clampi(to_seg, 0, held.segment_count() - 1)))
			trapped.dead = true
			continue
		crossings.append(Crossing.new(a, i, b, j, _decide_top(a, i, b, j), _hit_p[h]))
	_remove_dead_crossings()
	_update_under_passes(a, b)


func _remove_dead_crossings() -> void:
	var k: int = crossings.size() - 1
	while k >= 0:
		if crossings[k].dead:
			crossings.remove_at(k)
		k -= 1


## Index into the _hit arrays of the unclaimed intersection nearest to crossing c, or -1.
## `a` is the rope the _hit_i indices refer to.
func _nearest_hit(c: Crossing, a: Rope, track: int) -> int:
	var ci: int = c.seg_a if c.rope_a == a else c.seg_b
	var cj: int = c.seg_b if c.rope_a == a else c.seg_a
	var best: int = -1
	var best_score: int = 1 << 30
	for h in _hit_i.size():
		if _hit_claimed[h] != 0:
			continue
		var di: int = absi(_hit_i[h] - ci)
		var dj: int = absi(_hit_j[h] - cj)
		if di > track or dj > track:
			continue
		if di + dj < best_score:
			best_score = di + dj
			best = h
	return best


## Walks the crossing's segments toward the closest approach of the two ropes.
func _slide_toward_closest(c: Crossing, max_steps: int) -> void:
	var last_a: int = c.rope_a.segment_count() - 1
	var last_b: int = c.rope_b.segment_count() - 1
	for _k in max_steps:
		_closest_segment_params(
			_pt(c.rope_a, c.seg_a), _pt(c.rope_a, c.seg_a + 1),
			_pt(c.rope_b, c.seg_b), _pt(c.rope_b, c.seg_b + 1))
		var moved: bool = false
		if _cs <= 0.0 and c.seg_a > 0:
			c.seg_a -= 1
			moved = true
		elif _cs >= 1.0 and c.seg_a < last_a:
			c.seg_a += 1
			moved = true
		if _ct <= 0.0 and c.seg_b > 0:
			c.seg_b -= 1
			moved = true
		elif _ct >= 1.0 and c.seg_b < last_b:
			c.seg_b += 1
			moved = true
		if not moved:
			return


## True when the closest approach of the crossing's segments lies past the end of
## either rope - the other rope has slid off that end.
func _slid_off_end(c: Crossing) -> bool:
	_closest_segment_params(
		_pt(c.rope_a, c.seg_a), _pt(c.rope_a, c.seg_a + 1),
		_pt(c.rope_b, c.seg_b), _pt(c.rope_b, c.seg_b + 1))
	return _param_at_rope_end(c.rope_a, c.seg_a, _cs) or _param_at_rope_end(c.rope_b, c.seg_b, _ct)


func _param_at_rope_end(rope: Rope, seg: int, param: float) -> bool:
	return (seg == 0 and param <= 0.0001) or (seg == rope.segment_count() - 1 and param >= 0.9999)


## The under-pass that lets segment i of a slide under b (or j of b under a), or null.
func _under_pass_covers(a: Rope, i: int, b: Rope, j: int) -> UnderPass:
	for u in under_passes:
		if u.covers(a, i, b) or u.covers(b, j, a):
			return u
	return null


## Refreshes which segments each under-pass lies beneath; drops it once its loop is clear.
func _update_under_passes(a: Rope, b: Rope) -> void:
	var k: int = under_passes.size() - 1
	while k >= 0:
		var u: UnderPass = under_passes[k]
		k -= 1
		if not ((u.rope == a and u.over == b) or (u.rope == b and u.over == a)):
			continue
		u.over_segments.resize(0)
		for h in _hit_i.size():
			var seg_r: int = _hit_i[h] if u.rope == a else _hit_j[h]
			var seg_o: int = _hit_j[h] if u.rope == a else _hit_i[h]
			if seg_r >= u.seg_from and seg_r <= u.seg_to:
				u.over_segments.append(seg_o)
		if u.over_segments.is_empty() and not _under_pass_touching(u):
			under_passes.erase(u)


## True while any segment of the passing loop is still within rope thickness of `over`
## (so it doesn't snap into collision while half underneath).
func _under_pass_touching(u: UnderPass) -> bool:
	var min_d: float = (u.rope.thickness + u.over.thickness) * 0.5
	for i in range(u.seg_from, u.seg_to + 1):
		var r0: Vector2 = _pt(u.rope, i)
		var r1: Vector2 = _pt(u.rope, i + 1)
		for j in u.over.segment_count():
			var o0: Vector2 = _pt(u.over, j)
			var o1: Vector2 = _pt(u.over, j + 1)
			_closest_segment_params(r0, r1, o0, o1)
			if r0.lerp(r1, _cs).distance_to(o0.lerp(o1, _ct)) < min_d:
				return true
	return false


## Threading check for a new intersection between ropes a (segment i) and b (segment j).
## If it is the held pin's lifted end crossing rope X, and X lies on top of the held rope
## at the held rope's crossing nearest that end, returns that crossing; else null.
func _trapping_crossing(a: Rope, i: int, b: Rope, j: int) -> Crossing:
	if held_pin == null:
		return null
	var held: Rope = held_pin.rope
	if held != a and held != b:
		return null
	var seg_h: int = i if held == a else j
	if not held.is_segment_lifted(seg_h):
		return null
	var other: Rope = b if held == a else a
	var end_seg: int = 0 if held.end_index_of(held_pin) == 0 else held.segment_count() - 1
	var nearest: Crossing = null
	var nearest_d: int = 1 << 30
	for c in crossings:
		if c.dead or (c.rope_a != held and c.rope_b != held):
			continue
		var d: int = absi(c.segment_of(held) - end_seg)
		if d < nearest_d:
			nearest_d = d
			nearest = c
	if nearest == null:
		return null
	if nearest.other_rope(held) != other or nearest.top != other:
		return null
	return nearest


## Keeps every crossing crossing: if its two segments have drifted apart (and it isn't
## sliding off an end), pull them back together. This is what stops a rope trapped
## underneath from being pulled out sideways.
func _enforce_crossings() -> void:
	for c in crossings:
		if _retrack_locally(c):
			continue
		var a: Rope = c.rope_a
		var b: Rope = c.rope_b
		var p: int = a.first + c.seg_a
		var q: int = b.first + c.seg_b
		var a0: Vector2 = _pos[p]
		var a1: Vector2 = _pos[p + 1]
		var b0: Vector2 = _pos[q]
		var b1: Vector2 = _pos[q + 1]
		_closest_segment_params(a0, a1, b0, b1)
		var s: float = _cs
		var t: float = _ct
		if _param_at_rope_end(a, c.seg_a, s) or _param_at_rope_end(b, c.seg_b, t):
			continue
		var gap: Vector2 = b0.lerp(b1, t) - a0.lerp(a1, s)
		var d: float = gap.length()
		if d < 0.0001:
			continue
		var n: Vector2 = gap / d
		var wa0: float = _inv[p] * (1.0 - s)
		var wa1: float = _inv[p + 1] * s
		var wb0: float = _inv[q] * (1.0 - t)
		var wb1: float = _inv[q + 1] * t
		var denom: float = wa0 * (1.0 - s) + wa1 * s + wb0 * (1.0 - t) + wb1 * t
		if denom <= 0.0:
			continue
		# Close the gap plus a hair, so the segments actually cross again.
		var k: float = (d + 0.5) * CROSSING_STIFFNESS / denom
		_pos[p] = a0 + n * (k * wa0)
		_pos[p + 1] = a1 + n * (k * wa1)
		_pos[q] = b0 - n * (k * wb0)
		_pos[q + 1] = b1 - n * (k * wb1)


## If the crossing's segments, or their direct neighbours, still intersect, moves the
## crossing onto that pair and returns true (nothing to enforce).
func _retrack_locally(c: Crossing) -> bool:
	var a: Rope = c.rope_a
	var b: Rope = c.rope_b
	for di in [0, -1, 1]:
		var i: int = c.seg_a + di
		if i < 0 or i >= a.segment_count():
			continue
		for dj in [0, -1, 1]:
			var j: int = c.seg_b + dj
			if j < 0 or j >= b.segment_count():
				continue
			var p: int = a.first + i
			var q: int = b.first + j
			if Geometry2D.segment_intersects_segment(_pos[p], _pos[p + 1], _pos[q], _pos[q + 1]) != null:
				c.seg_a = i
				c.seg_b = j
				return true
	return false


## Top rope of a brand-new crossing: the held pin's lifted end goes over. Otherwise
## (shouldn't happen - collision keeps ropes apart) fall back to layer heights.
func _decide_top(a: Rope, i: int, b: Rope, j: int) -> Rope:
	var a_lifted: bool = a.is_segment_lifted(i)
	var b_lifted: bool = b.is_segment_lifted(j)
	if a_lifted != b_lifted:
		return a if a_lifted else b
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
		var q: int = c.bottom().first + c.bottom_segment()
		_friction_mid[k] = (_pos[q] + _pos[q + 1]) * 0.5


func _apply_crossing_friction() -> void:
	for k in mini(crossings.size(), _friction_mid.size()):
		var c: Crossing = crossings[k]
		var top: Rope = c.top
		var ts: int = c.top_segment()
		if top.is_segment_lifted(ts):
			continue
		var q: int = c.bottom().first + c.bottom_segment()
		var moved: Vector2 = (_pos[q] + _pos[q + 1]) * 0.5 - _friction_mid[k]
		if moved.length_squared() < 0.0001:
			continue
		var push: Vector2 = moved * CROSSING_FRICTION
		for p: int in range(top.first + ts, top.first + ts + 2):
			if _inv[p] > 0.0:
				_pos[p] += push
				_prev[p] += push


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
		_draw_crossing_patch(c.top, ts)
	# 2b. Where a slack loop is sliding out under a rope, that rope is drawn over it.
	for u in under_passes:
		for seg in u.over_segments:
			_draw_crossing_patch(u.over, seg)
	# 3. The held pin's lifted end floats above everything, with a shadow.
	for rope in order:
		var first_l: int = -1
		var last_l: int = -1
		for i in rope.point_count():
			if rope.is_lifted(i):
				if first_l < 0:
					first_l = i
				last_l = i
		if first_l >= 0:
			_draw_rope_range(rope, maxi(first_l - 1, 0), mini(last_l + 1, rope.point_count() - 1), true)


## Redraws `rope` around segment `seg` so it sits on top. Outline over a short range,
## fill wider so the outline's cut ends land on the rope's own outline (no seams).
func _draw_crossing_patch(rope: Rope, seg: int) -> void:
	var reach: int = _overlap_range(rope, rope) + 1
	var last: int = rope.point_count() - 1
	_draw_rope_range(rope, maxi(seg - reach, 0), mini(seg + 1 + reach, last), false,
		maxi(seg - reach - 1, 0), mini(seg + 2 + reach, last))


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
