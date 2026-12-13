class_name RopeRenderer
extends Node2D
## Draws ropes as smooth curves: each rope's simulation points are run through a
## Catmull-Rom spline and drawn with Line2D (round joints and caps, antialiased).
## Ropes are shaded as rounded tubes (a gradient across the line's width).
## Layering: ropes in draw order, then at every crossing the top rope is patched over the
## bottom one, casting a soft shadow on it, then the held pin's lifted end (with a shadow). Pins sit above all of it,
## except a pin going under a rope, which is drawn under that rope.

## Curve points per rope segment.
const SUBDIVISIONS: int = 3
const OUTLINE_EXTRA: float = 5.0
## Where a rope is patched on top it casts a soft shadow on the rope underneath, reaching
## this far (px) beyond its outline on each side.
const GAP: float = 5.0
const CROSS_SHADOW: Color = Color(0, 0, 0, 0.2)
const CROSS_SHADOW_SHIFT: Vector2 = Vector2(2, 4)
## Tube shading across a rope: [position from one edge to the other, brightness].
const TUBE_SHADE: Array[Vector2] = [Vector2(0.0, 0.72), Vector2(0.16, 0.95), Vector2(0.34, 1.0), Vector2(0.6, 0.92), Vector2(1.0, 0.62)]
## The fill colour is lightened by this so the shaded tube averages out near its true colour.
const TUBE_LIGHTEN: float = 0.14
## Elastic ropes: a stripe every this many rope points.
const STRIPE_EVERY: int = 3
const SHADOW_OFFSET: Vector2 = Vector2(6, 10)
const SHADOW_COLOR: Color = Color(0, 0, 0, 0.18)
const Z_PATCH: int = 100
## A pin going under a rope, and the rope patched over it.
const Z_COVERED_PIN: int = 150
const Z_COVER: int = 160
const Z_LIFTED: int = 200
## Pins and the debug overlay must use z_index above this.
const Z_TOP: int = 300

var world: RopeWorld

var _tube: ImageTexture = _make_tube()
var _base: Array[Line2D] = []
var _pool: Array[Line2D] = []
var _pool_used: int = 0
## Smoothed curve of each rope this frame (same order as world.ropes).
var _curves: Array[PackedVector2Array] = []


## Rebuilds every line from the world's current state. Call after each simulation step.
func refresh() -> void:
	_pool_used = 0
	_ensure_base_lines(world.ropes.size() * 2)
	_curves.resize(world.ropes.size())
	for k in world.ropes.size():
		_curves[k] = _smooth(world.ropes[k].points)

	# 1. Every rope, outline then fill, lowest draw order first.
	for k in world.ropes.size():
		var rope: Rope = world.ropes[k]
		var z: int = int(rope.base_height) * 2
		_set_line(_base[k * 2], _curves[k], rope.thickness + OUTLINE_EXTRA, _outline(rope), z, true)
		_set_line(_base[k * 2 + 1], _curves[k], rope.thickness, _fill(rope), z + 1, true, true)
		if rope.elastic:
			_draw_stripes(rope, z + 1)

	# 2. At each crossing, the top rope is redrawn over the bottom one.
	for c in world.crossings:
		if not c.top.is_segment_lifted(c.top_segment()):
			_patch_crossing(c)
	# 2b. Where slack is sliding out under (or over) a rope, whichever is on top is drawn over.
	for u in world.under_passes:
		if u.on_top:
			for seg in u.rope_segments:
				_patch(u.rope, seg, Z_PATCH)
		else:
			for seg in u.over_segments:
				_patch(u.over, seg, Z_PATCH)

	# 3. A pin whose end is going under a rope is drawn under that rope (with its rope
	# end), and the covering rope is patched over it.
	var covered: Dictionary = {}
	var seg_out: PackedInt32Array = PackedInt32Array()
	for pin in world.pins:
		var cover: Rope = world.pin_cover(pin, seg_out)
		if cover == null:
			pin.z_index = Z_TOP
			continue
		pin.z_index = Z_COVERED_PIN
		covered[pin.rope] = true
		var reach: int = ceili((Pin.RADIUS * 1.3 + cover.thickness) / cover.segment_length) + 1
		_patch_range(cover, seg_out[0] - reach, seg_out[0] + 1 + reach, Z_COVER)

	# 4. The held pin's lifted end floats above everything, with a shadow (or, going
	# under a rope, sits just below it).
	for rope in world.ropes:
		var first_l: int = -1
		var last_l: int = -1
		for i in rope.point_count():
			if rope.is_lifted(i):
				if first_l < 0:
					first_l = i
				last_l = i
		if first_l >= 0:
			_draw_lifted(rope, maxi(first_l - 2, 0), mini(last_l + 2, rope.point_count() - 1), covered.has(rope))

	for k in range(_pool_used, _pool.size()):
		_pool[k].visible = false


## Redraws the top rope over the crossing. The patch stops halfway to any nearby crossing
## where that rope is underneath, so it never paints over the other rope (or its gap) there.
func _patch_crossing(c: Crossing) -> void:
	var rope: Rope = c.top
	var seg: int = c.top_segment()
	var reach: int = world.overlap_range(rope, rope) + 1
	var from: int = seg - reach
	var to: int = seg + 1 + reach
	for other in world.crossings:
		if other == c or other.bottom() != rope:
			continue
		# Keep the patch (its fill runs one point further, plus a round cap) clear of the
		# other rope and the gap drawn around it.
		var clear: float = other.top.thickness * 0.5 + GAP + OUTLINE_EXTRA + rope.thickness * 0.5
		var keep: int = ceili(clear / rope.segment_length) + 1
		var b: int = other.bottom_segment()
		if b > seg and b - keep < to:
			to = maxi(seg + 1, b - keep)
		elif b < seg and b + 1 + keep > from:
			from = mini(seg, b + 1 + keep)
	_patch_range(rope, from, to, Z_PATCH)


## Redraws `rope` around segment `seg` on top. The outline has flat ends; the fill runs a
## little wider with round ends, so the outline's cut edges land on the rope's own outline
## and no seam shows.
func _patch(rope: Rope, seg: int, z: int) -> void:
	var reach: int = world.overlap_range(rope, rope) + 1
	_patch_range(rope, seg - reach, seg + 1 + reach, z)


## Redraws rope points from..to of `rope` at draw order z (see _patch).
func _patch_range(rope: Rope, from: int, to: int, z: int) -> void:
	var last: int = rope.point_count() - 1
	var curve: PackedVector2Array = _curves[world.ropes.find(rope)]
	var outline_pts: PackedVector2Array = _slice(curve, maxi(from, 0), mini(to, last))
	var fill_pts: PackedVector2Array = _slice(curve, maxi(from - 1, 0), mini(to + 1, last))
	# Shorter than the patch, with round ends, so it fades into the crossing instead of ending square.
	# A very short patch (at a rope end) has no room for one.
	if outline_pts.size() > 7:
		var shadow: PackedVector2Array = outline_pts.slice(3, -3)
		for k in shadow.size():
			shadow[k] += CROSS_SHADOW_SHIFT
		_set_line(_take(), shadow, rope.thickness + OUTLINE_EXTRA + GAP, CROSS_SHADOW, z - 1, true)
	_set_line(_take(), outline_pts, rope.thickness + OUTLINE_EXTRA, _outline(rope), z, false)
	_set_line(_take(), fill_pts, rope.thickness, _fill(rope), z + 1, true, true)


## Elastic rope: light stripes across it at every STRIPE_EVERY-th point. They are tied to
## the rope's points, so they spread apart visibly as the rope stretches.
func _draw_stripes(rope: Rope, z: int) -> void:
	var pts: PackedVector2Array = rope.points
	var half: float = rope.thickness * 0.5 - 2.0
	for i in range(STRIPE_EVERY, pts.size() - STRIPE_EVERY, STRIPE_EVERY):
		var along: Vector2 = (pts[i + 1] - pts[i - 1]).normalized()
		var across: Vector2 = along.orthogonal() * half
		_set_line(_take(), PackedVector2Array([pts[i] - across, pts[i] + across]), 4.0, rope.color.lightened(0.55), z, false)


func _draw_lifted(rope: Rope, from: int, to: int, under: bool) -> void:
	var curve: PackedVector2Array = _curves[world.ropes.find(rope)]
	var pts: PackedVector2Array = _slice(curve, from, to)
	if under:
		_set_line(_take(), pts, rope.thickness + OUTLINE_EXTRA, _outline(rope), Z_COVERED_PIN - 3, true)
		_set_line(_take(), pts, rope.thickness, _fill(rope), Z_COVERED_PIN - 2, true, true)
		return
	var shadow: PackedVector2Array = pts.duplicate()
	for k in shadow.size():
		shadow[k] += SHADOW_OFFSET
	_set_line(_take(), shadow, rope.thickness, SHADOW_COLOR, Z_LIFTED, true)
	_set_line(_take(), pts, rope.thickness + OUTLINE_EXTRA, _outline(rope), Z_LIFTED + 1, true)
	_set_line(_take(), pts, rope.thickness, _fill(rope).lightened(0.15), Z_LIFTED + 2, true, true)


func _outline(rope: Rope) -> Color:
	return _fade(rope, Look.outline(rope.color))


## Ghost ropes are pale, and see-through while falling.
func _fill(rope: Rope) -> Color:
	return _fade(rope, rope.color.lightened(0.45) if rope.ghost else rope.color)


func _fade(rope: Rope, color: Color) -> Color:
	return Color(color, 0.35) if rope.falling else color


## Catmull-Rom through all points (end tangents clamped), SUBDIVISIONS points per segment.
func _smooth(points: PackedVector2Array) -> PackedVector2Array:
	var n: int = points.size()
	var out: PackedVector2Array = PackedVector2Array()
	if n < 2:
		return out
	out.resize((n - 1) * SUBDIVISIONS + 1)
	var k: int = 0
	for i in n - 1:
		var p0: Vector2 = points[maxi(i - 1, 0)]
		var p1: Vector2 = points[i]
		var p2: Vector2 = points[i + 1]
		var p3: Vector2 = points[mini(i + 2, n - 1)]
		for s in SUBDIVISIONS:
			var t: float = float(s) / float(SUBDIVISIONS)
			var t2: float = t * t
			var t3: float = t2 * t
			out[k] = 0.5 * ((2.0 * p1) + (p2 - p0) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (3.0 * p1 - p0 - 3.0 * p2 + p3) * t3)
			k += 1
	out[k] = points[n - 1]
	return out


## Curve points covering rope points from..to.
func _slice(curve: PackedVector2Array, from: int, to: int) -> PackedVector2Array:
	return curve.slice(from * SUBDIVISIONS, to * SUBDIVISIONS + 1)


func _ensure_base_lines(count: int) -> void:
	while _base.size() < count:
		var line: Line2D = _new_line()
		_base.append(line)
	for k in _base.size():
		_base[k].visible = k < count


func _take() -> Line2D:
	if _pool_used >= _pool.size():
		_pool.append(_new_line())
	var line: Line2D = _pool[_pool_used]
	_pool_used += 1
	line.visible = true
	return line


func _new_line() -> Line2D:
	var line: Line2D = Line2D.new()
	line.joint_mode = Line2D.LINE_JOINT_ROUND
	line.antialiased = true
	line.texture_mode = Line2D.LINE_TEXTURE_NONE
	add_child(line)
	return line


## White, shaded across its height: a Line2D stretched with it looks like a tube.
static func _make_tube() -> ImageTexture:
	var img: Image = Image.create(4, 32, false, Image.FORMAT_RGBA8)
	for y in img.get_height():
		var t: float = (float(y) + 0.5) / float(img.get_height())
		var v: float = TUBE_SHADE[0].y
		for i in range(1, TUBE_SHADE.size()):
			var a: Vector2 = TUBE_SHADE[i - 1]
			var b: Vector2 = TUBE_SHADE[i]
			if t >= a.x and t <= b.x:
				v = lerpf(a.y, b.y, (t - a.x) / (b.x - a.x))
		for x in img.get_width():
			img.set_pixel(x, y, Color(v, v, v))
	return ImageTexture.create_from_image(img)


func _set_line(line: Line2D, pts: PackedVector2Array, width: float, color: Color, z: int, round_caps: bool, tube: bool = false) -> void:
	line.texture = _tube if tube else null
	line.texture_mode = Line2D.LINE_TEXTURE_STRETCH if tube else Line2D.LINE_TEXTURE_NONE
	if tube:
		color = color.lightened(TUBE_LIGHTEN)
	line.points = pts
	line.width = width
	line.default_color = color
	line.z_index = z
	var cap: Line2D.LineCapMode = Line2D.LINE_CAP_ROUND if round_caps else Line2D.LINE_CAP_NONE
	line.begin_cap_mode = cap
	line.end_cap_mode = cap
