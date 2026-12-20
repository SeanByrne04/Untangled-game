class_name RopeWorld
extends Node2D
## Rope simulation (drawing is done by RopeRenderer). Position-based ropes with fixed length, bending
## resistance, rope-rope collision and persistent crossings with over/under.
## Crossings never flip. Only the held pin travels over ropes; a crossing it makes
## has the dragged rope on top (over only: nothing is ever threaded underneath). A crossing
## is removed only when the top rope slides off it at a rope end, or is pulled back over.
## See .claude/skills/rope-physics/SKILL.md.
##
## All rope points live in flat arrays here (_pos, _prev, ...); each Rope knows where its
## points start (`first`). Ropes get a copy of their points after every step.

## A ghost rope was knocked loose and started to fall.
signal ghosted(rope: Rope)

## Px per second a knocked-loose ghost rope falls.
const FALL_SPEED: float = 900.0
## Extra reach (px) on top of resting contact that still counts as touching a ghost rope.
const GHOST_TOUCH: float = 1.5
const SUBSTEPS: int = 2
const ITERATIONS: int = 4
## Velocity kept per frame (applied per substep as DAMPING^(1/SUBSTEPS)). Lower = heavier,
## slower ropes that don't whip.
const DAMPING: float = 0.93
## Bending: max turn per joint (degrees), so ropes curve instead of folding into kinks.
const MAX_BEND_DEGREES: float = 25.0
const BEND_STIFFNESS: float = 0.5
## After each substep the bend limit is enforced hard (stiffness 1) for this many passes,
## so a fast whip can never leave a folded corner. Slight length error is fixed next substep.
const CURVATURE_PASSES: int = 2
## Points lifted at the held end (the pin's point and its neighbour), so the pin
## and the 1-2 segments touching it can pass over other ropes.
const LIFT_POINTS: int = 2
## The held pin can't pull its rope longer than this (rope pulls taut instead).
const MAX_STRETCH: float = 1.04
## How strongly (per solver iteration) a stretched elastic segment pulls back to its rest length.
const ELASTIC_STIFFNESS: float = 0.06
## Elastic spring-back: a free end moves back this share of the rope's excess length per
## frame, at most ELASTIC_RECOIL_MAX px, while the excess is over ELASTIC_RECOIL_MIN px.
const ELASTIC_RECOIL_RATE: float = 0.08
const ELASTIC_RECOIL_MAX: float = 5.0
const ELASTIC_RECOIL_MIN: float = 3.0
## Held pin smoothing: fraction of the way to the finger per substep, and max px per substep.
const PIN_FOLLOW: float = 0.35
const MAX_PIN_STEP: float = 8.0
## No rope point moves faster than this (px per substep) from momentum. Two ropes closing
## on each other can then never jump past one another in one substep (2 x 7 < thickness),
## so fast moves can't tunnel through.
const MAX_POINT_STEP: float = 7.0
## A crossing may slide this many segments per step (beyond the overlap zone) and stay the same crossing.
const CROSSING_TRACK_EXTRA: int = 4
## How hard a crossing pulls two ropes back together if they start to separate mid-rope.
const CROSSING_STIFFNESS: float = 1.0
## How much a top rope is carried along when the rope under it moves sideways (0..1).
const CROSSING_FRICTION: float = 0.5
const COLLISION_STIFFNESS: float = 0.6
## Shallowest crossing angle (as sine) that still widens the overlap zone (~20 degrees).
const MIN_OVERLAP_SIN: float = 0.35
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
## A rope is solid to itself: its own segments collide when at least this many segments
## apart (closer ones are neighbours along a bend, which the bend limit keeps apart).
const SELF_GAP: int = 4
## Collision pairs are picked once per frame from the frame's candidates with this much
## slack (px) for movement within the frame.
const CONTACT_SLACK: float = MAX_PIN_STEP * SUBSTEPS
## The broad phase runs once per frame, so its pairs allow this much movement (px): the
## most the held pin can travel in one frame.
const FRAME_SLACK: float = MAX_PIN_STEP * SUBSTEPS
## Segments per broad-phase box.
const CHUNK: int = 4
## A wrap's two crossings are kept at least this many rope thicknesses apart, so it stays
## visibly open instead of collapsing.
const WRAP_GAP: float = 3.5

var ropes: Array[Rope] = []
var pins: Array[Pin] = []
## Fixed studs no rope owns (FixedPin): solid to ropes and to moving pins.
var anchors: Array[Pin] = []
## Pins and anchors, as indexed by _pin_cand.
var _solid: Array[Pin] = []
var crossings: Array[Crossing] = []
## Slack loops sliding out under a rope after a threaded pull (see UnderPass).
var under_passes: Array[UnderPass] = []
## Area every rope point and pin is kept inside.
var bounds: Rect2 = Rect2(0, 0, 720, 1280)
var held_pin: Pin
## The finger's recent path for the held pin, so a lagging pin follows it round corners
## instead of cutting straight across to where the finger is now.
var _trail: PackedVector2Array = PackedVector2Array()
## A released pin easing into a slot (moves like a held pin, but isn't lifted).
var gliding_pin: Pin
var _glide_target: Vector2 = Vector2.ZERO
var asleep: bool = false
## Microseconds the last step() took (debug overlay).
var last_step_usec: int = 0
## Debug: times a rope was squeezed into another and pushed back out (see _add_tunnel).
var passthrough_count: int = 0

# Flat simulation state, all ropes back to back.
var _pos: PackedVector2Array = PackedVector2Array()
var _prev: PackedVector2Array = PackedVector2Array()
var _height: PackedFloat32Array = PackedFloat32Array()
var _inv: PackedFloat32Array = PackedFloat32Array()
var _rope_of: PackedInt32Array = PackedInt32Array()
## Per point (as segment start): half rope thickness + half segment length, for broad phase.
var _half_extent: PackedFloat32Array = PackedFloat32Array()
## Per point: segment length of its rope (for the crossing hit pre-check).
var _seg_len: PackedFloat32Array = PackedFloat32Array()
## Segment midpoints, refreshed by _build_candidates.
var _mid: PackedVector2Array = PackedVector2Array()
## Bit k set on a segment if it lies in crossing k's overlap zone (crossings 0..62).
var _zone_mask: PackedInt64Array = PackedInt64Array()
## Bit k set on segments of under-pass k's passing range / of the rope it passes under.
var _under_mask: PackedInt64Array = PackedInt64Array()
var _under_over_mask: PackedInt64Array = PackedInt64Array()
var _zlo: PackedInt32Array = PackedInt32Array()
var _zhi: PackedInt32Array = PackedInt32Array()
var _saved_pos: PackedVector2Array = PackedVector2Array()
var _saved_prev: PackedVector2Array = PackedVector2Array()
var _quiet_frames: int = 0
## Per point: inverse mass, or 0 while its rope sleeps (so other ropes can't move it).
var _w: PackedFloat32Array = PackedFloat32Array()
## Per rope: 1 while simulated. A rope nothing is moving goes to sleep on its own.
var _rope_awake: PackedByteArray = PackedByteArray()
var _rope_quiet: PackedInt32Array = PackedInt32Array()
var _renderer: RopeRenderer

# Broad phase: segment p = points p..p+1 (same rope), boxed in chunks.
var _chunk_box: Array[Rect2] = []
var _chunk_from: PackedInt32Array = PackedInt32Array()
var _chunk_to: PackedInt32Array = PackedInt32Array()
## Candidate segment pairs (p, q), rope of p < rope of q. All of them, and the ones that collide.
var _cand: PackedInt32Array = PackedInt32Array()
## Overlaps between ropes that no crossing explains (something got squeezed through):
## segment pairs (p, q) and the side p must go back to (normal pointing from q to p).
## Solved like collisions until the two are clear again. Never become crossings.
var _tunnel: PackedInt32Array = PackedInt32Array()
var _tunnel_n: PackedVector2Array = PackedVector2Array()
var _tunnel_keys: Dictionary = {}
## Positions at the start of the frame (which side of each other ropes were on).
var _frame_pos: PackedVector2Array = PackedVector2Array()
## While laying out a level every intersection is a real crossing.
var _detecting: bool = false
## Pin-vs-segment candidates for this frame: (pin index, segment start point) pairs.
var _pin_cand: PackedInt32Array = PackedInt32Array()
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
# Closest-point results from _closest_segment_params.
var _cs: float = 0.0
var _ct: float = 0.0


func _ready() -> void:
	_renderer = RopeRenderer.new()
	_renderer.world = self
	add_child(_renderer)
	move_child(_renderer, 0)


func clear() -> void:
	for pin in pins:
		pin.queue_free()
	for anchor in anchors:
		anchor.queue_free()
	anchors.clear()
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
	_w.resize(0)
	_rope_awake.resize(0)
	_rope_quiet.resize(0)
	_rope_of.resize(0)
	_half_extent.resize(0)
	_seg_len.resize(0)
	_clear_tunnels()
	_frame_pos.resize(0)
	wake()


func add_rope(rope: Rope, start_pin: Pin, end_pin: Pin) -> void:
	rope.pin_start = start_pin
	rope.pin_end = end_pin
	start_pin.rope = rope
	end_pin.rope = rope
	start_pin.color = rope.color
	end_pin.color = rope.color
	start_pin.world = self
	end_pin.world = self
	start_pin.position = rope.points[0]
	end_pin.position = rope.points[rope.point_count() - 1]
	rope.first = _pos.size()
	var ri: int = ropes.size()
	ropes.append(rope)
	pins.append(start_pin)
	pins.append(end_pin)
	add_child(start_pin)
	add_child(end_pin)
	start_pin.z_index = RopeRenderer.Z_TOP
	end_pin.z_index = RopeRenderer.Z_TOP
	for i in rope.point_count():
		_pos.append(rope.points[i])
		_prev.append(rope.points[i])
		_height.append(rope.heights[i])
		_inv.append(rope.inv_mass(i))
		_w.append(rope.inv_mass(i))
		_rope_of.append(ri)
		_half_extent.append((rope.thickness + rope.segment_length) * 0.5)
		_seg_len.append(rope.segment_length)
	_rope_awake.append(1)
	_rope_quiet.append(0)
	wake()


func add_anchor(anchor: Pin) -> void:
	anchors.append(anchor)
	add_child(anchor)
	anchor.z_index = RopeRenderer.Z_TOP
	wake()


## Builds the crossing list from the current geometry; tops come from point heights.
## Call once after a level is laid out.
func detect_initial_crossings() -> void:
	crossings.clear()
	_clear_tunnels()
	_build_candidates()
	_build_masks()
	_detecting = true
	_update_crossings()
	_detecting = false
	_sync_ropes()
	_renderer.refresh()


## Puts `over` on top at the crossing of `over` and `under` nearest `near` (within 120 px).
## For laying out a level's starting over/under. Returns false if there is no such crossing.
func set_crossing_top(over: Rope, under: Rope, near: Vector2) -> bool:
	var best: Crossing = null
	var best_d: float = 120.0
	for c in crossings:
		if (c.rope_a == over and c.rope_b == under) or (c.rope_a == under and c.rope_b == over):
			var d: float = c.point.distance_to(near)
			if d < best_d:
				best_d = d
				best = c
	if best == null:
		return false
	best.top = over
	_renderer.refresh()
	return true


func other_pin(pin: Pin) -> Pin:
	return pin.rope.pin_end if pin == pin.rope.pin_start else pin.rope.pin_start


func wake() -> void:
	asleep = false
	_quiet_frames = 0
	for k in ropes.size():
		_wake_rope(k)


## Wakes one rope (the one being moved). Ropes it touches wake as it reaches them.
func _wake_for(rope: Rope) -> void:
	asleep = false
	_wake_rope(ropes.find(rope))


func _wake_rope(k: int) -> void:
	if ropes[k].falling:
		return
	_rope_quiet[k] = 0
	if _rope_awake[k] == 1:
		return
	_rope_awake[k] = 1
	var rope: Rope = ropes[k]
	for p in range(rope.first, rope.first + rope.point_count()):
		_w[p] = _inv[p]


func _sleep_rope(k: int) -> void:
	_rope_awake[k] = 0
	var rope: Rope = ropes[k]
	for p in range(rope.first, rope.first + rope.point_count()):
		_w[p] = 0.0
		_prev[p] = _pos[p]


func is_rope_awake(rope: Rope) -> bool:
	return _rope_awake[ropes.find(rope)] == 1


## Eases a released pin to `target` (e.g. into a slot) over the next frames instead of
## teleporting it, so its rope can't be yanked through other ropes.
func glide_pin(pin: Pin, target: Vector2) -> void:
	gliding_pin = pin
	_glide_target = target
	_wake_for(pin.rope)


# --- Held pin --------------------------------------------------------------

func grab(pin: Pin) -> void:
	if held_pin != null or not pin.can_grab() or pin.rope.falling:
		return
	held_pin = pin
	_trail.clear()
	if gliding_pin == pin:
		gliding_pin = null
	pin.on_grab()
	# Only the pin's end is lifted. Existing crossings and draw order stay as they are.
	var rope: Rope = pin.rope
	var from_start: bool = rope.end_index_of(pin) == 0
	var last: int = rope.point_count() - 1
	for k in mini(LIFT_POINTS, rope.point_count()):
		_set_height(rope, k if from_start else last - k, Rope.LIFT_HEIGHT)
	_wake_for(rope)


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
	_wake_for(rope)


func _set_height(rope: Rope, i: int, h: float) -> void:
	rope.heights[i] = h
	_height[rope.first + i] = h


# --- Step ------------------------------------------------------------------

func step(delta: float) -> void:
	if asleep and held_pin == null and gliding_pin == null and not _any_self_moving() and not _any_falling():
		last_step_usec = 0
		return
	var t0: int = Time.get_ticks_usec()
	for pin in pins:
		if not pin.rope.falling:
			pin.physics_step(delta)
	_fall(delta)
	_elastic_recoil()
	for m in _movers():
		_wake_for(m.rope)
	var held_from: Vector2 = held_pin.position if held_pin != null else Vector2.ZERO
	if held_pin != null:
		var at: Vector2 = _clamp_point(held_pin.drag_target, 0.0)
		if _trail.is_empty() or _trail[-1].distance_to(at) >= 4.0:
			_trail.append(at)
			if _trail.size() > 64:
				_trail.remove_at(0)
	var damping: float = pow(DAMPING, 1.0 / float(SUBSTEPS))
	_frame_pos = _pos.duplicate()
	_build_candidates()
	_wake_touched_ropes()
	_build_contacts()
	for _s in SUBSTEPS:
		var movers: Array[Pin] = _movers()
		if movers.is_empty():
			_substep(damping)
			continue
		# Fixed length: if moving a pin would overstretch its rope, undo the substep and try
		# a shorter move for that pin (half, then none). Whatever a rope is caught on still
		# gets pushed, so a taut rope drags its tangle instead of stretching or cutting through.
		var old_pos: PackedVector2Array = PackedVector2Array()
		var targets: PackedVector2Array = PackedVector2Array()
		var attempt: PackedInt32Array = PackedInt32Array()
		for m in movers:
			old_pos.append(m.position)
			targets.append(_pin_target(m, _goal_of(m)))
			attempt.append(0)
		_saved_pos = _pos
		_saved_prev = _prev
		var blocked: PackedByteArray = PackedByteArray()
		blocked.resize(movers.size())
		for _try in 3:
			for k in movers.size():
				movers[k].position = old_pos[k].lerp(targets[k], 1.0 - 0.5 * float(attempt[k]))
			_substep(damping)
			var retry: bool = false
			for k in movers.size():
				if _stretch(movers[k].rope) <= max_stretch(movers[k].rope) and not _end_escaping(movers[k]):
					continue
				if attempt[k] == 2:
					blocked[k] = 1
				else:
					attempt[k] += 1
					retry = true
			if not retry:
				break
			_pos = _saved_pos
			_prev = _saved_prev
		for k in movers.size():
			var m: Pin = movers[k]
			if m == gliding_pin:
				if m.position.distance_to(_glide_target) < 0.5:
					m.position = _glide_target
					gliding_pin = null
				elif blocked[k] == 1:
					_end_glide()
			elif m != held_pin and blocked[k] == 1:
				m.on_blocked()
	# A pin that can't get nearer (rope taut, anchor in the way) drops the corner it was heading for.
	if held_pin != null and _trail.size() > 1 and held_pin.position.distance_to(held_from) < 1.0:
		_trail.remove_at(0)
	_build_masks()
	_update_crossings()
	_prune_tunnels()
	_sync_ropes()
	_update_sleep()
	_check_ghosts()
	last_step_usec = Time.get_ticks_usec() - t0
	_renderer.refresh()


## The rope is too taut to pull the pin to the slot centre: it stops where it is (still
## touching the slot) and stays locked in it.
func _end_glide() -> void:
	gliding_pin = null


func _substep(damping: float) -> void:
	_store_friction_midpoints()
	_integrate(damping)
	_apply_pins()
	for iter in ITERATIONS:
		_solve_distance(iter % 2 == 1)
		if iter == ITERATIONS - 1:
			_solve_tethers()
		_solve_collisions()
		_solve_tunnels()
		# The two costliest passes run every other iteration; the hard passes below finish them.
		if iter % 2 == 1:
			_solve_bending(BEND_STIFFNESS)
			_solve_pin_collisions()
		_enforce_crossings()
		_spread_wraps()
	for _k in CURVATURE_PASSES:
		_solve_bending(1.0)
		_solve_distance(_k % 2 == 1)
	_solve_pin_collisions()
	_solve_collisions()
	_solve_tunnels()
	_clamp_to_bounds()
	_apply_crossing_friction()


## Where a moving pin goes this substep: eased toward `goal`, at most MAX_PIN_STEP,
## never farther from its other pin than the rope is long, outside anchors, inside the board.
func _pin_target(pin: Pin, goal: Vector2) -> Vector2:
	# A finger is eased toward; a self-moving pin already asks for one small step, so it goes there.
	var follow: float = PIN_FOLLOW if pin == held_pin or pin == gliding_pin else 1.0
	var move: Vector2 = (goal - pin.position) * follow
	var target: Vector2 = pin.position + move.limit_length(MAX_PIN_STEP)
	var anchor: Vector2 = other_pin(pin).position
	var reach: float = pin.rope.rest_length * (Rope.ELASTIC_MAX_STRETCH * 0.97 if pin.rope.elastic else 0.995)
	var off: Vector2 = target - anchor
	if off.length() > reach:
		target = anchor + off.normalized() * reach
	for stud in anchors:
		var away: Vector2 = target - stud.position
		if away.length() < Pin.RADIUS * 2.0:
			target = stud.position + away.normalized() * Pin.RADIUS * 2.0
	return _clamp_point(target, 0.0)


func _integrate(damping: float) -> void:
	for p in _pos.size():
		if _w[p] == 0.0:
			continue
		var cur: Vector2 = _pos[p]
		var vel: Vector2 = ((cur - _prev[p]) * damping).limit_length(MAX_POINT_STEP)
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
		if _rope_awake[_rope_of[rope.first]] == 0:
			continue
		var seg: float = rope.segment_length
		var seg_max: float = seg * Rope.ELASTIC_MAX_STRETCH
		var n: int = rope.point_count() - 1
		for k in n:
			var p: int = rope.first + (n - 1 - k if backward else k)
			var a: Vector2 = _pos[p]
			var b: Vector2 = _pos[p + 1]
			var delta: Vector2 = b - a
			var dist: float = delta.length()
			if dist < 0.0001:
				continue
			var wa: float = _w[p]
			var wb: float = _w[p + 1]
			var w: float = wa + wb
			if w == 0.0:
				continue
			var want: float = dist - seg
			if rope.elastic and dist > seg:
				# Elastic: a soft spring back toward rest length, hard stop at the max stretch.
				want = maxf(dist - seg_max, (dist - seg) * ELASTIC_STIFFNESS)
			var corr: Vector2 = delta * (want / (dist * w))
			_pos[p] = a + corr * wa
			_pos[p + 1] = b - corr * wb


## Tethers (long-range attachments): a point can never be farther from either pin than
## its distance along the rope. One-sided, so they only stop stretching - slack curves are
## untouched. Keeps long ropes from going stretchy when pulled hard.
func _solve_tethers() -> void:
	for rope in ropes:
		if _rope_awake[_rope_of[rope.first]] == 0:
			continue
		var seg: float = rope.segment_length * (Rope.ELASTIC_MAX_STRETCH if rope.elastic else 1.0)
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
	return pin == held_pin or pin == gliding_pin or (pin.rope != null and pin.rope.falling) or pin.is_self_moving()


## Pins moving this substep: the held one, one gliding into a slot, and self-moving ones.
func _movers() -> Array[Pin]:
	var out: Array[Pin] = []
	if held_pin != null:
		out.append(held_pin)
	if gliding_pin != null and gliding_pin != held_pin:
		out.append(gliding_pin)
	for pin in pins:
		if pin != held_pin and pin != gliding_pin and not pin.rope.falling and pin.is_self_moving():
			out.append(pin)
	return out


func _any_self_moving() -> bool:
	for pin in pins:
		if pin != held_pin and pin != gliding_pin and not pin.rope.falling and pin.is_self_moving():
			return true
	return false


func _goal_of(pin: Pin) -> Vector2:
	if pin == held_pin:
		# Corners closer than one full eased step are passed, so the pin keeps full speed.
		while _trail.size() > 1 and pin.position.distance_to(_trail[0]) < MAX_PIN_STEP / PIN_FOLLOW:
			_trail.remove_at(0)
		return _trail[0] if _trail.size() > 1 else pin.drag_target
	if pin == gliding_pin:
		return _glide_target
	return pin.self_target


## How far `pin` could move along `dir` (unit) - up to `max_dist` - before touching another
## rope or the board edge. Its own rope and lifted ends don't count. 0 if it already
## touches something that way.
func clearance(pin: Pin, dir: Vector2, max_dist: float) -> float:
	var limit: float = max_dist
	# Board edge.
	var edge: Rect2 = bounds.grow(-Pin.RADIUS)
	for axis in 2:
		if dir[axis] > 0.0001:
			limit = minf(limit, (edge.end[axis] - pin.position[axis]) / dir[axis])
		elif dir[axis] < -0.0001:
			limit = minf(limit, (edge.position[axis] - pin.position[axis]) / dir[axis])
	limit = maxf(limit, 0.0)
	if not _pin_touches_rope_at(pin, pin.position + dir * limit):
		return limit
	if _pin_touches_rope_at(pin, pin.position + dir * 0.5):
		return 0.0
	var lo: float = 0.0
	var hi: float = limit
	for _i in 8:
		var mid: float = (lo + hi) * 0.5
		if _pin_touches_rope_at(pin, pin.position + dir * mid):
			hi = mid
		else:
			lo = mid
	return lo


## True if a pin centred at `c` would touch any other rope (see clearance()). Its own rope
## never stops it: that is dragged or pushed along instead.
func _pin_touches_rope_at(pin: Pin, c: Vector2) -> bool:
	for stud in anchors:
		if stud.position.distance_to(c) < Pin.RADIUS * 2.0:
			return true
	for rope in ropes:
		if rope == pin.rope or rope.falling:
			continue
		var touch: float = Pin.RADIUS + rope.thickness * 0.5
		for i in rope.segment_count():
			var p: int = rope.first + i
			if _height[p] >= Rope.LIFT_HEIGHT or _height[p + 1] >= Rope.LIFT_HEIGHT:
				continue
			if Geometry2D.get_closest_point_to_segment(c, _pos[p], _pos[p + 1]).distance_squared_to(c) < touch * touch:
				return true
	return false


## The point on another rope (not `pin`'s own, not lifted) nearest `pin`, if within
## `radius` of its centre line: {rope, index}, or {} if none.
func nearest_rope_point(pin: Pin, radius: float) -> Dictionary:
	var best: Dictionary = {}
	var best_d: float = radius * radius
	for rope in ropes:
		if rope == pin.rope or rope.falling:
			continue
		for i in rope.point_count():
			var p: int = rope.first + i
			if _height[p] >= Rope.LIFT_HEIGHT:
				continue
			var d: float = _pos[p].distance_squared_to(pin.position)
			if d < best_d:
				best_d = d
				best = {"rope": rope, "index": i}
	return best


## Pushes the rope points touching `pin` (other ropes only) by `push` - a weight pin's load
## on the rope it rests on, say. Wakes those ropes.
func press(pin: Pin, push: Vector2) -> void:
	var reach: float = Pin.RADIUS + 4.0
	for k in ropes.size():
		var rope: Rope = ropes[k]
		if rope == pin.rope or rope.falling:
			continue
		var touched: bool = false
		for i in rope.point_count():
			var p: int = rope.first + i
			if _inv[p] == 0.0:
				continue
			if _pos[p].distance_squared_to(pin.position) < (reach + rope.thickness * 0.5) * (reach + rope.thickness * 0.5):
				_pos[p] += push
				touched = true
		if touched:
			_wake_rope(k)


## Bending: each joint may turn at most MAX_BEND_DEGREES. Measured as how far the middle
## point sags off the midpoint of its neighbours; too much sag pulls the middle point toward
## that midpoint (and the neighbours slightly the other way). One-sided, so gentle curves
## are left alone and a rope at rest is never straightened.
func _solve_bending(stiffness: float) -> void:
	var sag_ratio: float = sin(deg_to_rad(MAX_BEND_DEGREES) * 0.5)
	for rope in ropes:
		if _rope_awake[_rope_of[rope.first]] == 0:
			continue
		var max_sag: float = rope.segment_length * sag_ratio
		for p in range(rope.first + 1, rope.first + rope.point_count() - 1):
			var a: Vector2 = _pos[p - 1]
			var b: Vector2 = _pos[p]
			var c: Vector2 = _pos[p + 1]
			var h: Vector2 = b - (a + c) * 0.5
			var sag: float = h.length()
			if sag <= max_sag:
				continue
			var wa: float = _w[p - 1]
			var wb: float = _w[p]
			var wc: float = _w[p + 1]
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
			var w: float = _w[p] + _w[p + 2]
			if w == 0.0:
				continue
			var corr: Vector2 = delta * ((dist - min_d) / (dist * w) * stiffness)
			_pos[p] = a2 + corr * _w[p]
			_pos[p + 2] = c2 - corr * _w[p + 2]


func _update_sleep() -> void:
	var moving: Array[Rope] = []
	for m in _movers():
		moving.append(m.rope)
	var all_asleep: bool = true
	for k in ropes.size():
		if _rope_awake[k] == 0:
			continue
		var rope: Rope = ropes[k]
		if moving.has(rope) or _rope_speed(rope) >= SLEEP_SPEED:
			_rope_quiet[k] = 0
		else:
			_rope_quiet[k] += 1
			if _rope_quiet[k] >= SLEEP_FRAMES:
				_sleep_rope(k)
				continue
		all_asleep = false
	asleep = all_asleep
	_quiet_frames = 0


## Wakes sleeping ropes that a moving segment of an awake rope could reach this frame
## (touching it, or crossing it).
func _wake_touched_ropes() -> void:
	var min_move: float = SLEEP_SPEED / float(SUBSTEPS)
	var min_move2: float = min_move * min_move
	var k: int = 0
	while k < _cand.size():
		var p: int = _cand[k]
		var q: int = _cand[k + 1]
		k += 2
		var rp: int = _rope_of[p]
		var rq: int = _rope_of[q]
		if _rope_awake[rp] == _rope_awake[rq]:
			continue
		var mover: int = p if _rope_awake[rp] == 1 else q
		if _pos[mover].distance_squared_to(_prev[mover]) >= min_move2 \
				or _pos[mover + 1].distance_squared_to(_prev[mover + 1]) >= min_move2:
			_wake_rope(rq if mover == p else rp)


## Largest point movement of one rope over the last substep, scaled to px per frame.
func _rope_speed(rope: Rope) -> float:
	var best: float = 0.0
	for p in range(rope.first, rope.first + rope.point_count()):
		best = maxf(best, _pos[p].distance_squared_to(_prev[p]))
	return sqrt(best) * float(SUBSTEPS)


## Copies the flat simulation state into each rope (for drawing, debug and tests).
func _sync_ropes() -> void:
	for rope in ropes:
		rope.points = _pos.slice(rope.first, rope.first + rope.point_count())


func is_settled() -> bool:
	if held_pin != null or gliding_pin != null or _any_self_moving() or _any_falling():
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


## A stretched elastic rope springs back once neither end is held or moving: each free end
## (not sitting in a slot) is pulled back along the rope, a little each frame, until the
## rope is at its rest length. Ends in slots stay, so the rope pulls on its tangle instead.
func _elastic_recoil() -> void:
	for k in ropes.size():
		var rope: Rope = ropes[k]
		if not rope.elastic:
			continue
		var excess: float = (_stretch(rope) - 1.0) * rope.rest_length
		if excess < ELASTIC_RECOIL_MIN:
			continue
		# Only once let go: while an end is held (or moving) the stretch is the player's pull.
		if _pin_is_moving(rope.pin_start) or _pin_is_moving(rope.pin_end):
			continue
		var last: int = rope.point_count() - 1
		for end in 2:
			var pin: Pin = rope.pin_start if end == 0 else rope.pin_end
			if _pin_is_moving(pin) or pin.slot != null or not pin.can_grab():
				continue
			var next: Vector2 = _pos[rope.first + (1 if end == 0 else last - 1)]
			var pull: float = minf(excess * ELASTIC_RECOIL_RATE, ELASTIC_RECOIL_MAX)
			pin.position = _clamp_point(pin.position + (next - pin.position).limit_length(pull), 0.0)
			_wake_rope(k)


## How far `rope` may stretch before a moving pin is stopped (ratio of rest length).
func max_stretch(rope: Rope) -> float:
	return Rope.ELASTIC_MAX_STRETCH if rope.elastic else MAX_STRETCH


## Current length / rest length of `rope`.
func stretch_of(rope: Rope) -> float:
	return _stretch(rope)


## The rope lying over `pin` (its rope end goes under that rope right where the pin is),
## or null. Used to draw the pin under it. `out_seg` gets that rope's nearest segment.
func pin_cover(pin: Pin, out_seg: PackedInt32Array) -> Rope:
	var rope: Rope = pin.rope
	var from_start: bool = rope.end_index_of(pin) == 0
	var end_seg: int = 0 if from_start else rope.segment_count() - 1
	for c in crossings:
		if c.bottom() == rope and absi(c.bottom_segment() - end_seg) <= c.overlap_segs + 2:
			if _pin_touches(pin, c.top, out_seg):
				return c.top
	return null


## The crossing on `rope` nearest (along the rope) to its segment `end_seg`, or null.
func _nearest_crossing_to_end(rope: Rope, end_seg: int) -> Crossing:
	var nearest: Crossing = null
	var nearest_d: int = 1 << 30
	for c in crossings:
		if c.dead or (c.rope_a != rope and c.rope_b != rope):
			continue
		var d: int = absi(c.segment_of(rope) - end_seg)
		if d < nearest_d:
			nearest_d = d
			nearest = c
	return nearest


func _pin_touches(pin: Pin, other: Rope, out_seg: PackedInt32Array) -> bool:
	var best: float = INF
	var best_seg: int = -1
	for j in other.segment_count():
		var a: Vector2 = _pt(other, j)
		var b: Vector2 = _pt(other, j + 1)
		var d: float = Geometry2D.get_closest_point_to_segment(pin.position, a, b).distance_to(pin.position)
		if d < best:
			best = d
			best_seg = j
	if best < Pin.RADIUS * 1.2 + other.thickness * 0.5:
		out_seg.resize(1)
		out_seg[0] = best_seg
		return true
	return false


func _pt(rope: Rope, i: int) -> Vector2:
	return _pos[rope.first + i]


# --- Ghost ropes -------------------------------------------------------------

func _any_falling() -> bool:
	for rope in ropes:
		if rope.falling:
			return true
	return false


## Knocks loose any ghost rope that is locked in its slots and being touched.
func _check_ghosts() -> void:
	for k in ropes.size():
		var rope: Rope = ropes[k]
		if not rope.ghost or rope.falling or not rope.pin_start.is_in_matching_slot() or not rope.pin_end.is_in_matching_slot():
			continue
		# Not while it is still being placed.
		if (held_pin != null and held_pin.rope == rope) or (gliding_pin != null and gliding_pin.rope == rope):
			continue
		if _is_touched(rope):
			_knock_loose(k)


## True if another rope or another rope's pin touches `rope`.
func _is_touched(rope: Rope) -> bool:
	for c in crossings:
		if c.rope_a == rope or c.rope_b == rope:
			return true
	for other in ropes:
		if other == rope or other.falling:
			continue
		for i in other.point_count():
			var at: Vector2 = _pt(other, i)
			var reach: float = (rope.thickness + other.thickness) * 0.5 + COLLISION_MARGIN + GHOST_TOUCH
			if i == 0 or i == other.point_count() - 1:
				reach = Pin.RADIUS + rope.thickness * 0.5 + GHOST_TOUCH
			for j in rope.segment_count():
				if Geometry2D.get_closest_point_to_segment(at, _pt(rope, j), _pt(rope, j + 1)).distance_squared_to(at) < reach * reach:
					return true
	return false


func _knock_loose(k: int) -> void:
	var rope: Rope = ropes[k]
	for i in range(crossings.size() - 1, -1, -1):
		if crossings[i].rope_a == rope or crossings[i].rope_b == rope:
			crossings.remove_at(i)
	for i in range(under_passes.size() - 1, -1, -1):
		if under_passes[i].rope == rope or under_passes[i].over == rope:
			under_passes.remove_at(i)
	_clear_tunnels()
	_sleep_rope(k)
	rope.falling = true
	for pin: Pin in [rope.pin_start, rope.pin_end]:
		pin.on_dislodged()
		if pin.slot != null:
			pin.slot.occupant = null
			pin.slot = null
		pin.modulate.a = 0.4
	asleep = false
	ghosted.emit(rope)


## Drops falling ropes, keeping their shape, until their lowest point reaches the bottom.
func _fall(delta: float) -> void:
	for k in ropes.size():
		var rope: Rope = ropes[k]
		if not rope.falling:
			continue
		var lowest: float = 0.0
		for p in range(rope.first, rope.first + rope.point_count()):
			lowest = maxf(lowest, _pos[p].y)
		var drop: float = minf(FALL_SPEED * delta, bounds.end.y - Pin.RADIUS - lowest)
		if drop <= 0.5:
			rope.falling = false
			rope.pin_start.modulate.a = 1.0
			rope.pin_end.modulate.a = 1.0
			_wake_rope(k)
			continue
		for p in range(rope.first, rope.first + rope.point_count()):
			_pos[p].y += drop
			_prev[p] = _pos[p]
		rope.pin_start.position.y += drop
		rope.pin_end.position.y += drop
		asleep = false


# --- Bounds ----------------------------------------------------------------

func _clamp_point(p: Vector2, margin: float) -> Vector2:
	return Vector2(
		clampf(p.x, bounds.position.x + margin, bounds.end.x - margin),
		clampf(p.y, bounds.position.y + margin, bounds.end.y - margin))


func _clamp_to_bounds() -> void:
	for rope in ropes:
		if _rope_awake[_rope_of[rope.first]] == 0:
			continue
		var m: float = rope.thickness * 0.5
		var inside: Rect2 = bounds.grow(-m)
		for p in range(rope.first, rope.first + rope.point_count()):
			if not inside.has_point(_pos[p]) and _w[p] > 0.0:
				_pos[p] = _clamp_point(_pos[p], m)


# --- Broad phase -----------------------------------------------------------

## Boxes each rope in chunks of CHUNK segments, then lists segment pairs from overlapping
## chunks that are close enough to touch or cross at any time this frame. Run once per frame;
## _build_contacts narrows it down to the pairs that collide.
func _build_candidates() -> void:
	_mid.resize(_pos.size())
	_chunk_box.resize(0)
	_chunk_from.resize(0)
	_chunk_to.resize(0)
	for rope in ropes:
		if rope.falling:
			continue
		var last: int = rope.first + rope.point_count() - 1
		for from in range(rope.first, last, CHUNK):
			var to: int = mini(from + CHUNK, last)
			_mid[from] = (_pos[from] + _pos[from + 1]) * 0.5
			var box: Rect2 = Rect2(_mid[from], Vector2.ZERO)
			for p in range(from + 1, to):
				_mid[p] = (_pos[p] + _pos[p + 1]) * 0.5
				box = box.expand(_mid[p])
			_chunk_box.append(box.grow(_half_extent[from]))
			_chunk_from.append(from)
			_chunk_to.append(to)

	_cand.resize(0)
	var extra: float = COLLISION_MARGIN + FRAME_SLACK
	var chunks: int = _chunk_from.size()
	for i in chunks:
		var box: Rect2 = _chunk_box[i].grow(extra)
		var ra: int = _rope_of[_chunk_from[i]]
		# Chunks are in rope order, so j > i keeps the rope of p at or below the rope of q.
		# Within one chunk nothing is SELF_GAP apart.
		for j in range(i + 1, chunks):
			if not box.intersects(_chunk_box[j], true):
				continue
			var same: bool = _rope_of[_chunk_from[j]] == ra
			for p in range(_chunk_from[i], _chunk_to[i]):
				var mp: Vector2 = _mid[p]
				var ep: float = _half_extent[p] + extra
				for q in range(maxi(_chunk_from[j], p + SELF_GAP) if same else _chunk_from[j], _chunk_to[j]):
					var reach: float = ep + _half_extent[q]
					if mp.distance_squared_to(_mid[q]) <= reach * reach:
						_cand.append(p)
						_cand.append(q)
	_build_pin_candidates()


## Pins resting on the board (not held or gliding) are solid: ropes can't pass over them,
## only a moving pin passes over ropes. Lists the segments near each resting pin, leaving
## out the end of the pin's own rope.
func _build_pin_candidates() -> void:
	_pin_cand.resize(0)
	_solid = pins + anchors
	for k in _solid.size():
		var pin: Pin = _solid[k]
		if _pin_is_moving(pin):
			continue
		# A rope pin ignores the few segments at its own end; an anchor has none.
		var own_rope: int = -1
		var own_end: int = 0
		var skip: int = 0
		var own: Rope = pin.rope
		if own != null:
			own_rope = _rope_of[own.first]
			own_end = own.first + (0 if own.end_index_of(pin) == 0 else own.segment_count() - 1)
			skip = ceili((Pin.RADIUS + own.thickness * 0.5 + COLLISION_MARGIN) / own.segment_length) + 1
		var c: Vector2 = pin.position
		var pad: float = Pin.RADIUS + COLLISION_MARGIN + FRAME_SLACK
		for i in _chunk_from.size():
			if not _chunk_box[i].grow(pad).has_point(c):
				continue
			for q in range(_chunk_from[i], _chunk_to[i]):
				if not (_rope_of[q] == own_rope and absi(q - own_end) <= skip):
					var reach: float = pad + _half_extent[q]
					if c.distance_squared_to(_mid[q]) <= reach * reach:
						_pin_cand.append(k)
						_pin_cand.append(q)


func _clear_tunnels() -> void:
	_tunnel.resize(0)
	_tunnel_n.resize(0)
	_tunnel_keys.clear()


## Records an unexplained overlap of segments p and q, remembering which side p was on at
## the start of the frame.
func _add_tunnel(p: int, q: int) -> void:
	if p > q:
		var tmp: int = p
		p = q
		q = tmp
	var key: int = p * 65536 + q
	if _tunnel_keys.has(key):
		return
	passthrough_count += 1
	var a0: Vector2 = _frame_pos[p] if _frame_pos.size() == _pos.size() else _prev[p]
	var a1: Vector2 = _frame_pos[p + 1] if _frame_pos.size() == _pos.size() else _prev[p + 1]
	var b0: Vector2 = _frame_pos[q] if _frame_pos.size() == _pos.size() else _prev[q]
	var b1: Vector2 = _frame_pos[q + 1] if _frame_pos.size() == _pos.size() else _prev[q + 1]
	_closest_segment_params(a0, a1, b0, b1)
	var was: Vector2 = a0.lerp(a1, _cs) - b0.lerp(b1, _ct)
	if was.length_squared() < 0.01:
		# Already overlapping at frame start: go back the way p came from.
		was = ((_frame_pos[p] + _frame_pos[p + 1]) - (_pos[p] + _pos[p + 1])) if _frame_pos.size() == _pos.size() else Vector2.ZERO
		if was.length_squared() < 0.01:
			was = (b1 - b0).orthogonal()
	_tunnel.append(p)
	_tunnel.append(q)
	_tunnel_n.append(was.normalized())
	_tunnel_keys[key] = true
	_wake_rope(_rope_of[p])
	_wake_rope(_rope_of[q])


## Pushes each squeezed-through pair back to its own side.
func _solve_tunnels() -> void:
	for k in _tunnel_n.size():
		var p: int = _tunnel[k * 2]
		var q: int = _tunnel[k * 2 + 1]
		var n: Vector2 = _tunnel_n[k]
		var a0: Vector2 = _pos[p]
		var a1: Vector2 = _pos[p + 1]
		var b0: Vector2 = _pos[q]
		var b1: Vector2 = _pos[q + 1]
		_closest_segment_params(a0, a1, b0, b1)
		var s: float = _cs
		var t: float = _ct
		var min_d: float = (_half_extent[p] - _seg_len[p] * 0.5) + (_half_extent[q] - _seg_len[q] * 0.5) + COLLISION_MARGIN
		# Separation along the side normal, measured between the segments' extremes
		# so a segment lying across the other is pushed fully clear.
		var sep: float = minf(minf(a0.dot(n), a1.dot(n)) - maxf(b0.dot(n), b1.dot(n)), (a0.lerp(a1, s) - b0.lerp(b1, t)).dot(n))
		if sep >= min_d:
			continue
		var wa0: float = _w[p] * (1.0 - s)
		var wa1: float = _w[p + 1] * s
		var wb0: float = _w[q] * (1.0 - t)
		var wb1: float = _w[q + 1] * t
		var denom: float = wa0 * (1.0 - s) + wa1 * s + wb0 * (1.0 - t) + wb1 * t
		if denom <= 0.0:
			continue
		var corr: float = minf(min_d - sep, MAX_POINT_STEP * 2.0) * COLLISION_STIFFNESS / denom
		_pos[p] = a0 + n * (corr * wa0)
		_pos[p + 1] = a1 + n * (corr * wa1)
		_pos[q] = b0 - n * (corr * wb0)
		_pos[q + 1] = b1 - n * (corr * wb1)


## Drops squeezed pairs that are clear of each other again.
func _prune_tunnels() -> void:
	var k: int = _tunnel_n.size() - 1
	while k >= 0:
		var p: int = _tunnel[k * 2]
		var q: int = _tunnel[k * 2 + 1]
		var clear: bool = Geometry2D.segment_intersects_segment(_pos[p], _pos[p + 1], _pos[q], _pos[q + 1]) == null
		if clear:
			_closest_segment_params(_pos[p], _pos[p + 1], _pos[q], _pos[q + 1])
			var min_d: float = (_half_extent[p] - _seg_len[p] * 0.5) + (_half_extent[q] - _seg_len[q] * 0.5)
			clear = _pos[p].lerp(_pos[p + 1], _cs).distance_to(_pos[q].lerp(_pos[q + 1], _ct)) >= min_d * 0.9
		if clear:
			_tunnel_keys.erase(p * 65536 + q)
			_tunnel.remove_at(k * 2 + 1)
			_tunnel.remove_at(k * 2)
			_tunnel_n.remove_at(k)
		k -= 1


## Pushes rope segments out of resting pins (pins don't move). The held pin's lifted end
## still passes over them.
func _solve_pin_collisions() -> void:
	var k: int = 0
	while k < _pin_cand.size():
		var c: Vector2 = _solid[_pin_cand[k]].position
		var p: int = _pin_cand[k + 1]
		k += 2
		if _height[p] >= Rope.LIFT_HEIGHT or _height[p + 1] >= Rope.LIFT_HEIGHT:
			continue
		var a: Vector2 = _pos[p]
		var b: Vector2 = _pos[p + 1]
		var ab: Vector2 = b - a
		var len2: float = ab.length_squared()
		var t: float = 0.0 if len2 < 0.0001 else clampf((c - a).dot(ab) / len2, 0.0, 1.0)
		var n: Vector2 = a + ab * t - c
		var d: float = n.length()
		var min_d: float = Pin.RADIUS + (_half_extent[p] - _seg_len[p] * 0.5) + COLLISION_MARGIN
		if d >= min_d:
			continue
		if d < 0.0001:
			n = ab.orthogonal().normalized()
		else:
			n /= d
		var w0: float = _w[p] * (1.0 - t)
		var w1: float = _w[p + 1] * t
		var denom: float = w0 * (1.0 - t) + w1 * t
		if denom <= 0.0:
			continue
		var corr: float = (min_d - d) / denom
		_pos[p] = a + n * (corr * w0)
		_pos[p + 1] = b + n * (corr * w1)


## Picks this substep's collision pairs out of the frame's candidates: close enough to touch
## soon, neither lifted, and not overlapping on purpose (at a crossing, or a loop sliding under).
func _build_contacts() -> void:
	_build_masks()
	_coll.resize(0)
	var k: int = 0
	while k < _cand.size():
		var p: int = _cand[k]
		var q: int = _cand[k + 1]
		k += 2
		if _rope_awake[_rope_of[p]] == 0 and _rope_awake[_rope_of[q]] == 0:
			continue
		if not _tunnel_keys.is_empty() and _tunnel_keys.has(p * 65536 + q):
			continue
		var contact: float = _half_extent[p] + _half_extent[q] + COLLISION_MARGIN + CONTACT_SLACK
		if ((_pos[p] + _pos[p + 1]) * 0.5).distance_squared_to((_pos[q] + _pos[q + 1]) * 0.5) > contact * contact:
			continue
		if (_zone_mask[p] & _zone_mask[q]) != 0 or (_under_mask[p] & _under_over_mask[q]) != 0 \
				or (_under_over_mask[p] & _under_mask[q]) != 0:
			continue
		# Two parts of one rope that both sit at crossings may be stacked with another rope
		# between them (over it at one crossing, under it at the other): no self-collision.
		if _rope_of[p] == _rope_of[q] and _zone_mask[p] != 0 and _zone_mask[q] != 0:
			continue
		# The held pin's lifted end passes over ropes, its own included (the rest of a rope
		# is solid to itself, so pulling an end back along its rope makes a neat hairpin
		# instead of ramming the pin into it).
		if _height[p] >= Rope.LIFT_HEIGHT or _height[p + 1] >= Rope.LIFT_HEIGHT \
				or _height[q] >= Rope.LIFT_HEIGHT or _height[q + 1] >= Rope.LIFT_HEIGHT:
			continue
		_coll.append(p)
		_coll.append(q)


## Marks each crossing's overlap zone and each under-pass on per-segment bit masks, so the
## broad phase can filter pairs with a bitwise AND. Crossings past 62 fall back to a slow check.
func _build_masks() -> void:
	var n: int = _pos.size()
	_update_overlap_radii()
	_zone_mask.resize(n)
	_zone_mask.fill(0)
	_under_mask.resize(n)
	_under_mask.fill(0)
	_under_over_mask.resize(n)
	_under_over_mask.fill(0)
	var count: int = mini(crossings.size(), 62)
	# Zone of crossing k on rope_a is [_zlo[2k], _zhi[2k]], on rope_b [_zlo[2k+1], _zhi[2k+1]].
	_zlo.resize(count * 2)
	_zhi.resize(count * 2)
	for k in count:
		var c: Crossing = crossings[k]
		_zlo[2 * k] = maxi(c.seg_a - c.overlap_segs, 0)
		_zhi[2 * k] = mini(c.seg_a + c.overlap_segs, c.rope_a.segment_count() - 1)
		_zlo[2 * k + 1] = maxi(c.seg_b - c.overlap_segs, 0)
		_zhi[2 * k + 1] = mini(c.seg_b + c.overlap_segs, c.rope_b.segment_count() - 1)
	_trim_wrap_zones(count)
	for k in count:
		var c: Crossing = crossings[k]
		var bit: int = 1 << k
		for i in range(_zlo[2 * k], _zhi[2 * k] + 1):
			_zone_mask[c.rope_a.first + i] |= bit
		for i in range(_zlo[2 * k + 1], _zhi[2 * k + 1] + 1):
			_zone_mask[c.rope_b.first + i] |= bit
	for k in mini(under_passes.size(), 62):
		var u: UnderPass = under_passes[k]
		var bit: int = 1 << k
		for i in range(u.seg_from, u.seg_to + 1):
			_under_mask[u.rope.first + i] |= bit
		for j in u.over.segment_count():
			_under_over_mask[u.over.first + j] |= bit


## A wrap: two ropes crossing twice, close together, with opposite tops. The crossings' zones
## stop short of each other midway, so the ropes collide there and the loop between stays open.
func _trim_wrap_zones(count: int) -> void:
	for k1 in count:
		var c1: Crossing = crossings[k1]
		for k2 in range(k1 + 1, count):
			var c2: Crossing = crossings[k2]
			var same: bool = c1.rope_a == c2.rope_a and c1.rope_b == c2.rope_b
			var swapped: bool = c1.rope_a == c2.rope_b and c1.rope_b == c2.rope_a
			if (not same and not swapped) or c1.top == c2.top:
				continue
			for side in 2:
				var rope: Rope = c1.rope_a if side == 0 else c1.rope_b
				var i1: int = 2 * k1 + side
				var i2: int = 2 * k2 + (side if same else 1 - side)
				var s1: int = c1.segment_of(rope)
				var s2: int = c2.segment_of(rope)
				if absi(s2 - s1) > c1.overlap_segs + c2.overlap_segs + 2 or s1 == s2:
					continue
				var lo: int = mini(s1, s2)
				var hi: int = maxi(s1, s2)
				var mid: int = (lo + hi) / 2
				var cut_lo: int = maxi(lo + 1, mid - 1)
				var cut_hi: int = mini(hi - 1, mid + 1)
				if s1 < s2:
					_zhi[i1] = mini(_zhi[i1], cut_lo)
					_zlo[i2] = maxi(_zlo[i2], cut_hi)
				else:
					_zlo[i1] = maxi(_zlo[i1], cut_hi)
					_zhi[i2] = mini(_zhi[i2], cut_lo)


func _update_overlap_radii() -> void:
	for c in crossings:
		var da: Vector2 = _pt(c.rope_a, c.seg_a + 1) - _pt(c.rope_a, c.seg_a)
		var db: Vector2 = _pt(c.rope_b, c.seg_b + 1) - _pt(c.rope_b, c.seg_b)
		var sin_angle: float = 1.0
		if da.length_squared() > 0.0001 and db.length_squared() > 0.0001:
			sin_angle = absf(da.normalized().cross(db.normalized()))
		var min_d: float = (c.rope_a.thickness + c.rope_b.thickness) * 0.5 + COLLISION_MARGIN
		var seg: float = minf(c.rope_a.segment_length, c.rope_b.segment_length)
		var radius: float = min_d / maxf(sin_angle, MIN_OVERLAP_SIN)
		c.overlap_segs = maxi(overlap_range(c.rope_a, c.rope_b), ceili(radius / seg) + 1)


# --- Collision -------------------------------------------------------------

func _solve_collisions() -> void:
	var k: int = 0
	while k < _coll.size():
		var p: int = _coll[k]
		var q: int = _coll[k + 1]
		k += 2
		var a0: Vector2 = _pos[p]
		var a1: Vector2 = _pos[p + 1]
		var b0: Vector2 = _pos[q]
		var b1: Vector2 = _pos[q + 1]
		# Cheap reject: midpoints farther apart than both half-extents can't be touching.
		var reach: float = _half_extent[p] + _half_extent[q] + COLLISION_MARGIN
		if ((a0 + a1) * 0.5).distance_squared_to((b0 + b1) * 0.5) > reach * reach:
			continue
		var min_d: float = (_half_extent[p] - _seg_len[p] * 0.5) + (_half_extent[q] - _seg_len[q] * 0.5) + COLLISION_MARGIN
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
		var wa0: float = _w[p] * (1.0 - s)
		var wa1: float = _w[p + 1] * s
		var wb0: float = _w[q] * (1.0 - t)
		var wb1: float = _w[q + 1] * t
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
## Also how far a crossing patch extends when drawing.
func overlap_range(a: Rope, b: Rope) -> int:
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
		if _rope_of[p] == _rope_of[q]:
			continue
		# Two segments can only intersect if their midpoints are within half their lengths.
		var reach: float = (_seg_len[p] + _seg_len[q]) * 0.6
		if ((_pos[p] + _pos[p + 1]) * 0.5).distance_squared_to((_pos[q] + _pos[q + 1]) * 0.5) > reach * reach:
			continue
		var hit: Variant = Geometry2D.segment_intersects_segment(_pos[p], _pos[p + 1], _pos[q], _pos[q + 1])
		if hit != null:
			_all_hit_p.append(p)
			_all_hit_q.append(q)
			_all_hit_pt.append(hit)
	for ai in ropes.size():
		for bi in range(ai + 1, ropes.size()):
			_update_pair_crossings(ropes[ai], ropes[bi])


func _update_pair_crossings(a: Rope, b: Rope) -> void:
	var overlap: int = overlap_range(a, b)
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
		if best >= 0 and _under_held_tip(c, _hit_i[best] if c.rope_a == a else _hit_j[best], _hit_j[best] if c.rope_a == a else _hit_i[best]):
			best = -1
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
		elif held_pin != null and c.top == held_pin.rope and _in_held_tail(c.segment_of(held_pin.rope), track):
			# Lost at the held pin's lifted tip with the held rope on top: the end has slid
			# off over the other rope, and its slack follows over the top.
			_start_under_pass(c, true)
		# Otherwise keep it: _enforce_crossings pulls the ropes back together.
	_remove_dead_crossings()

	# 3. Intersections nobody tracks are new crossings, unless they are just the
	#    overlap zone of an existing crossing wiggling.
	for h in _hit_i.size():
		if _hit_claimed[h] != 0:
			continue
		var i: int = _hit_i[h]
		var j: int = _hit_j[h]
		if (_near_crossing(a, i, b, j, overlap) and not _held_tip_hit(a, i, b, j)) or _under_pass_covers(a, i, b, j) != null:
			continue
		var lying: Crossing = _lying_on_crossing(a, i, b, j)
		if lying != null:
			# Pulled back over the rope it was lying on: the same, over the top.
			_start_under_pass(lying, true)
			continue
		if not _detecting and not a.is_segment_lifted(i) and not b.is_segment_lifted(j):
			# Only the held pin's lifted end makes crossings. Any other overlap means a rope
			# was squeezed into another: push it back out instead.
			_add_tunnel(a.first + i, b.first + j)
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


## True if segment `seg` of the held rope is within `reach` segments of its lifted end. A
## fast pull can jump a short tail clean off the other rope before the tip itself loses it.
func _in_held_tail(seg: int, reach: int) -> bool:
	var rope: Rope = held_pin.rope
	var from_end: int = seg if rope.end_index_of(held_pin) == 0 else rope.segment_count() - 1 - seg
	return from_end < LIFT_POINTS + reach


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
	return (c.top == c.rope_a and _param_at_rope_end(c.rope_a, c.seg_a, _cs)) \
		or (c.top == c.rope_b and _param_at_rope_end(c.rope_b, c.seg_b, _ct))


func _param_at_rope_end(rope: Rope, seg: int, param: float) -> bool:
	return (seg == 0 and param <= 0.0001) or (seg == rope.segment_count() - 1 and param >= 0.9999)


## Threading: crossing `trapped` (held rope underneath) is removed and the held rope, from
## its held end up to just before its next crossing (or its far end), slides freely under
## the rope that was on top until it has cleared it.
func _start_under_pass(trapped: Crossing, on_top: bool = false) -> void:
	var held: Rope = held_pin.rope
	var over: Rope = trapped.other_rope(held)
	var from_start: bool = held.end_index_of(held_pin) == 0
	var end_seg: int = 0 if from_start else held.segment_count() - 1
	var far_seg: int = held.segment_count() - 1 if from_start else 0
	var trapped_seg: int = trapped.segment_of(held)
	for c in crossings:
		if c == trapped or c.dead or (c.rope_a != held and c.rope_b != held):
			continue
		var s: int = c.segment_of(held)
		var gap: int = c.overlap_segs + 1
		if from_start and s > trapped_seg:
			far_seg = mini(far_seg, s - gap)
		elif not from_start and s < trapped_seg:
			far_seg = maxi(far_seg, s + gap)
	if from_start:
		far_seg = maxi(far_seg, trapped_seg)
	else:
		far_seg = mini(far_seg, trapped_seg)
	trapped.dead = true
	for u in under_passes:
		if u.rope == held and u.over == over and u.on_top == on_top:
			u.seg_from = mini(u.seg_from, mini(end_seg, far_seg))
			u.seg_to = maxi(u.seg_to, maxi(end_seg, far_seg))
			return
	under_passes.append(UnderPass.new(held, over, end_seg, far_seg, on_top))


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
		u.rope_segments.resize(0)
		var hits: PackedInt32Array = PackedInt32Array()
		for h in _hit_i.size():
			var seg_r: int = _hit_i[h] if u.rope == a else _hit_j[h]
			var seg_o: int = _hit_j[h] if u.rope == a else _hit_i[h]
			if seg_r >= u.seg_from and seg_r <= u.seg_to:
				u.over_segments.append(seg_o)
				u.rope_segments.append(seg_r)
				hits.append(h)
		if u.over_segments.is_empty() and not _under_pass_touching(u):
			under_passes.erase(u)
		elif not _pin_is_moving(u.rope.pin_start) and not _pin_is_moving(u.rope.pin_end) \
				and _rope_speed(u.rope) < SETTLE_SPEED:
			# Let go part-way through and come to rest: whatever still lies under (or over)
			# the other rope is an ordinary crossing now - unless it is only a free loop lying on
			# top, which slides the rest of the way off.
			if u.on_top and _slide_loop_off(u, hits, a):
				under_passes.erase(u)
				continue
			for h in hits:
				var i: int = _hit_i[h]
				var j: int = _hit_j[h]
				if not _near_crossing(a, i, b, j, overlap_range(a, b)):
					crossings.append(Crossing.new(a, i, b, j, u.rope if u.on_top else u.over, _hit_p[h]))
			under_passes.erase(u)


## A rope let go while its pulled-back loop still lies over `u.over`: the loop crosses it
## twice with nothing inside, so nothing holds it. Moves the loop back to the near side.
## `hits` are its two intersections (indices into the _hit arrays; `a` is the _hit_i rope).
## False (leaving it alone) if it isn't a simple loop or a pin or rope lies inside it.
func _slide_loop_off(u: UnderPass, hits: PackedInt32Array, a: Rope) -> bool:
	if hits.size() != 2:
		return false
	var rope: Rope = u.rope
	var over: Rope = u.over
	var seg: PackedInt32Array = PackedInt32Array()
	var other: PackedInt32Array = PackedInt32Array()
	for h in hits:
		seg.append(_hit_i[h] if rope == a else _hit_j[h])
		other.append(_hit_j[h] if rope == a else _hit_i[h])
	var first: int = 0 if seg[0] < seg[1] else 1
	var from: int = seg[first]
	var to: int = seg[1 - first]
	if to <= from:
		return false
	for c in crossings:
		if (c.rope_a == rope or c.rope_b == rope) and c.segment_of(rope) >= from and c.segment_of(rope) <= to:
			return false
	var area: PackedVector2Array = PackedVector2Array([_hit_p[hits[first]]])
	for i in range(from + 1, to + 1):
		area.append(_pt(rope, i))
	area.append(_hit_p[hits[1 - first]])
	var o_from: int = other[1 - first]
	var o_to: int = other[first]
	for j in range(o_from + 1, o_to + 1) if o_from < o_to else range(o_from, o_to, -1):
		area.append(_pt(over, j))
	for pin in pins + anchors:
		if Geometry2D.is_point_in_polygon(pin.position, area):
			return false
	for third in ropes:
		if third == rope or third == over:
			continue
		for i in third.point_count():
			if Geometry2D.is_point_in_polygon(_pt(third, i), area):
				return false
	var near: Vector2 = _pt(rope, from)
	var keep: float = (rope.thickness + over.thickness) * 0.5 + COLLISION_MARGIN + 2.0
	for i in range(from + 1, to + 1):
		var at: Vector2 = _pt(rope, i)
		var best: Vector2 = Vector2.ZERO
		var along: Vector2 = Vector2.ZERO
		var best_d: float = INF
		for j in over.segment_count():
			var q: Vector2 = Geometry2D.get_closest_point_to_segment(at, _pt(over, j), _pt(over, j + 1))
			if q.distance_squared_to(at) < best_d:
				best_d = q.distance_squared_to(at)
				best = q
				along = _pt(over, j + 1) - _pt(over, j)
		var side: Vector2 = along.normalized().orthogonal()
		if side.dot(near - best) < 0.0:
			side = -side
		var p: int = rope.first + i
		_pos[p] = best + side * keep
		_prev[p] = _pos[p]
		rope.points[i] = _pos[p]
	_wake_for(rope)
	_wake_for(over)
	return true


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


## The held end's lifted segment is crossing rope X, and the
## held rope lies on top of X at its crossing nearest that end. Returns that crossing.
func _lying_on_crossing(a: Rope, i: int, b: Rope, j: int) -> Crossing:
	if held_pin == null:
		return null
	var held: Rope = held_pin.rope
	if held != a and held != b:
		return null
	if not held.is_segment_lifted(i if held == a else j):
		return null
	var other: Rope = b if held == a else a
	var end_seg: int = 0 if held.end_index_of(held_pin) == 0 else held.segment_count() - 1
	var nearest: Crossing = _nearest_crossing_to_end(held, end_seg)
	if nearest == null or nearest.other_rope(held) != other or nearest.top != held:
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
		if (c.top == a and _param_at_rope_end(a, c.seg_a, s)) or (c.top == b and _param_at_rope_end(b, c.seg_b, t)):
			continue
		var gap: Vector2 = b0.lerp(b1, t) - a0.lerp(a1, s)
		var d: float = gap.length()
		if d < 0.0001:
			continue
		var n: Vector2 = gap / d
		var wa0: float = _w[p] * (1.0 - s)
		var wa1: float = _w[p + 1] * s
		var wb0: float = _w[q] * (1.0 - t)
		var wb1: float = _w[q + 1] * t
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
	var p0: int = a.first + c.seg_a
	var q0: int = b.first + c.seg_b
	if Geometry2D.segment_intersects_segment(_pos[p0], _pos[p0 + 1], _pos[q0], _pos[q0 + 1]) != null:
		return true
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
		# Only sideways motion of the rope underneath carries the top rope. A rope sliding
		# along its own length under another (being pulled through) doesn't drag it.
		var along: Vector2 = (_pos[q + 1] - _pos[q]).normalized()
		moved -= along * moved.dot(along)
		if moved.length_squared() < 0.0001:
			continue
		var push: Vector2 = moved * CROSSING_FRICTION
		for p: int in range(top.first + ts, top.first + ts + 2):
			if _w[p] > 0.0:
				_pos[p] += push
				_prev[p] += push


## True when `pin`'s end is held under a rope (a crossing at its end segment with its rope
## underneath) and has come away from that rope: the move would draw it out from under.
func _end_escaping(pin: Pin) -> bool:
	var rope: Rope = pin.rope
	var end_seg: int = 0 if rope.end_index_of(pin) == 0 else rope.segment_count() - 1
	for c in crossings:
		if c.top == rope or (c.rope_a != rope and c.rope_b != rope) or c.segment_of(rope) != end_seg:
			continue
		var top: Rope = c.top
		var ts: int = c.top_segment()
		var near: Vector2 = Geometry2D.get_closest_point_to_segment(pin.position, _pt(top, ts), _pt(top, ts + 1))
		if near.distance_to(pin.position) > top.thickness * 0.5:
			return true
	return false


## A wrap: two crossings of the same two ropes with opposite tops, close along both ropes.
## Keeps their crossing points at least WRAP_GAP rope-thicknesses apart (shifting both ropes
## at each crossing together, so each still crosses), so the eye between them stays open.
func _spread_wraps() -> void:
	for k1 in crossings.size():
		var c1: Crossing = crossings[k1]
		for k2 in range(k1 + 1, crossings.size()):
			var c2: Crossing = crossings[k2]
			if c1.top == c2.top:
				continue
			if not ((c2.rope_a == c1.rope_a and c2.rope_b == c1.rope_b) or (c2.rope_a == c1.rope_b and c2.rope_b == c1.rope_a)):
				continue
			var a: Rope = c1.rope_a
			var b: Rope = c1.rope_b
			var min_d: float = (a.thickness + b.thickness) * 0.5 * WRAP_GAP
			var win: int = ceili(min_d / minf(a.segment_length, b.segment_length)) + 3
			if absi(c1.segment_of(a) - c2.segment_of(a)) > win or absi(c1.segment_of(b) - c2.segment_of(b)) > win:
				continue
			var p1: Vector2 = _crossing_point(c1)
			var p2: Vector2 = _crossing_point(c2)
			var d: float = p1.distance_to(p2)
			if d >= min_d or d < 0.0001:
				continue
			var push: Vector2 = (p1 - p2) / d * ((min_d - d) * 0.25)
			_shift_crossing(c1, push)
			_shift_crossing(c2, -push)


func _crossing_point(c: Crossing) -> Vector2:
	var a0: Vector2 = _pt(c.rope_a, c.seg_a)
	var a1: Vector2 = _pt(c.rope_a, c.seg_a + 1)
	var b0: Vector2 = _pt(c.rope_b, c.seg_b)
	var b1: Vector2 = _pt(c.rope_b, c.seg_b + 1)
	_closest_segment_params(a0, a1, b0, b1)
	return (a0.lerp(a1, _cs) + b0.lerp(b1, _ct)) * 0.5


func _shift_crossing(c: Crossing, push: Vector2) -> void:
	for p: int in [c.rope_a.first + c.seg_a, c.rope_a.first + c.seg_a + 1, c.rope_b.first + c.seg_b, c.rope_b.first + c.seg_b + 1]:
		_pos[p] += push * _w[p]


## True if crossing c, moved to segments (seg_a, seg_b), would sit on the held pin's lifted
## end with the held rope underneath. That end only ever passes over: it never takes a
## crossing it lies under along with it.
func _under_held_tip(c: Crossing, seg_a: int, seg_b: int) -> bool:
	if held_pin == null or c.top == held_pin.rope:
		return false
	if c.rope_a == held_pin.rope:
		return held_pin.rope.is_segment_lifted(seg_a)
	if c.rope_b == held_pin.rope:
		return held_pin.rope.is_segment_lifted(seg_b)
	return false


## True if segment i of a / j of b is the held pin's lifted end (it makes its own crossings).
func _held_tip_hit(a: Rope, i: int, b: Rope, j: int) -> bool:
	if held_pin == null:
		return false
	return (a == held_pin.rope and a.is_segment_lifted(i)) or (b == held_pin.rope and b.is_segment_lifted(j))
