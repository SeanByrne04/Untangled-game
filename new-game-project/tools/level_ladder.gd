class_name LevelLadder
extends RefCounted
## The level ladder (roadmap 4.3/4.4): what each level number gets - rope count, which pin
## and rope types, fixed pins (anchors), which solved shapes, how many starting crossings -
## and a random solved layout for it. Used by tools/scramble_level.gd --ladder.
## Tune here, then regenerate.
##
## - New types come early (INTRO). The level right after each intro uses only that type.
## - From then on types are mixed, including special pins on elastic ropes.
## - Solved shapes are not straight lines: curves, U bends nested round other ropes, ropes
##   lying close side by side, and ropes hooked round fixed pins.

const FIRST_GENERATED: int = 1
const LAST: int = 100
## Level where each type first appears.
const INTRO: Dictionary = {4: "fixed", 10: "weight", 20: "balloon", 30: "elastic", 40: "sticky"}
const COLOR_ORDER: Array[String] = ["red", "blue", "green", "yellow", "purple", "orange"]
const TOP_Y: Vector2 = Vector2(150, 300)
const BOTTOM_Y: Vector2 = Vector2(940, 1090)
const X_RANGE: Vector2 = Vector2(80, 640)
const Y_FLIP: float = 1240.0
const X_FLIP: float = 720.0
## Minimum gap between two solved routes, and between a slot and another route.
const ROUTE_GAP: float = 75.0
const SLOT_GAP: float = 72.0
## How far a solved route keeps from a fixed pin (rope half-width + pin radius + room).
const ANCHOR_GAP: float = 58.0
## Fixed pins in a wall: closer than a pin's width, so no rope passes between them.
const WALL_SPACING: float = 52.0


## The plan for level `n`: {ropes, types: Array[String] (special pin types in use, newest
## first), special_ends, elastic_ropes, anchors, hooks, all: String (type every pin or rope
## uses, "" if none), crossings: [lo, hi], difficulty, idea: String ("" if none)}.
static func plan(n: int) -> Dictionary:
	var p: Dictionary = {"ropes": 3, "types": [], "special_ends": 0, "elastic_ropes": 0, "anchors": 0, "hooks": 0,
		"all": "", "idea": INTRO.get(n, ""), "kinds": 0}
	var ropes: int = 3
	if n >= 8:
		ropes = 4
	if n >= 20:
		ropes = 5
	if n >= 60 and n % 2 == 0:
		ropes = 6
	# Types unlocked so far, newest first.
	var unlocked: Array[String] = []
	for m in [40, 30, 20, 10]:
		if n >= m:
			unlocked.append(INTRO[m])
	var all_type: String = ""
	if INTRO.has(n - 1):
		all_type = INTRO[n - 1]  # the level after an intro uses only that type
	var intro: bool = INTRO.has(n)
	if intro or all_type != "":
		ropes = 3 if n < 20 else 4
	p["ropes"] = ropes
	p["all"] = all_type
	# Fixed pins: one on level 4, then more as levels go on; the level after the intro hooks every rope.
	var anchors: int = 0
	if n >= 4:
		anchors = 1 + n / 30
		if n % 3 == 0 and n > 6:
			anchors += 1
		anchors = mini(anchors, 4)
	if all_type == "fixed":
		anchors = 3
	p["anchors"] = anchors
	# At most 2 hooked ropes: three hooks side by side don't fit the board's width.
	p["hooks"] = mini(mini(anchors, ropes - 1), 2) if all_type != "fixed" else 2
	# Which special types this level uses (the newest always, once it is introduced).
	var types: Array[String] = []
	var specials: Array[String] = []
	for t in unlocked:
		if t != "fixed" and t != "elastic":
			specials.append(t)
	if all_type != "" and all_type != "fixed":
		types.append(all_type)
	elif intro and INTRO[n] != "fixed":
		types.append(INTRO[n])
	elif n > 10:
		# A seeded mix: the newest type most often, older ones now and then.
		for k in unlocked.size():
			var t: String = unlocked[k]
			if t == "fixed":
				continue
			if k == 0 or (n + k * 3) % 4 != 0:
				types.append(t)
	var pin_types: Array[String] = []
	for t in types:
		if t != "elastic":
			pin_types.append(t)
	p["types"] = types
	var special_ends: int = 0
	if all_type != "" and all_type != "fixed" and all_type != "elastic":
		special_ends = ropes * 2
	elif intro and not pin_types.is_empty():
		special_ends = 2
	elif not pin_types.is_empty():
		special_ends = clampi(1 + n / 12, 1, 5)
	p["special_ends"] = special_ends
	if all_type == "elastic":
		p["elastic_ropes"] = ropes
	elif types.has("elastic"):
		p["elastic_ropes"] = 1 if intro else clampi(1 + n / 25, 1, 3)
	# Starting crossings: rise with the level; the intro levels are a little easier.
	var lo: int = 3 + n / 16
	if intro:
		lo = 3
	p["crossings"] = [lo, lo + 3]
	p["difficulty"] = clampi(1 + n / 10, 1, 10)
	# Every fifth level from 6 has a wall of fixed pins between one rope's two slots, so that
	# rope has no solution but to wrap round it.
	p["wall"] = n >= 6 and n % 5 == 1 and not intro and all_type == ""
	if p["wall"]:
		p["anchors"] = 0
		p["hooks"] = 0
		p["crossings"] = [3, 6]
	return p


## Star times [3-star, 2-star] (seconds) for a level: more ropes and crossings, more time.
static func star_times(ropes: int, crossings: int) -> Array[float]:
	var three: float = snappedf(20.0 + 9.0 * float(crossings) + 8.0 * float(ropes), 5.0)
	return [three, three * 2.0]


## A random solved layout for plan `p`: a recipe for scramble_level.gd {ropes: [{color,
## route, pins, type}], anchors: [[x, y]]}, or {} if no layout fitted (try another seed).
static func layout(p: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	# Arranging is cheap (no physics): try many arrangements before giving up on a seed.
	for _attempt in 80:
		var out: Dictionary = _try_layout(p, rng)
		if not out.is_empty():
			return out
	return {}


static func _try_layout(p: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var routes: Array[PackedVector2Array] = []
	var anchors: Array[Vector2] = []
	var count: int = p["ropes"]
	var hooks: int = p["hooks"]
	var gap: float = ROUTE_GAP if count <= 4 else ROUTE_GAP - 8.0
	if p["wall"]:
		var wall: Dictionary = _wall(rng)
		routes.append(wall["route"])
		anchors.append_array(wall["anchors"])
	# Hooked ropes first (each wraps its own fixed pin), then free shapes, then the rest.
	for _h in hooks:
		var placed: bool = false
		for _try in 300:
			var hook: Dictionary = _hook(rng)
			if _fits(hook["route"], routes, gap) and _clear_of_anchors(hook["route"], anchors, hook["anchor"]) \
					and _anchor_clear(hook["anchor"], routes, anchors):
				routes.append(hook["route"])
				anchors.append(hook["anchor"])
				placed = true
				break
		if not placed:
			return {}
	# Fixed pins that no rope hooks: placed where the other ropes must go round them.
	var loose: int = int(p["anchors"]) - hooks
	var kinds: Array[String] = []
	var kind_pool: Array[String] = ["curve", "curve", "u", "free", "long", "short"]
	if p["idea"] != "":
		kind_pool = ["curve", "long", "free"]
	for k in count - routes.size():
		kinds.append(kind_pool[rng.randi_range(0, kind_pool.size() - 1)])
	for kind in kinds:
		var placed: bool = false
		for _try in 400:
			var r: PackedVector2Array = _random_route(kind, rng)
			if _fits(r, routes, gap) and _clear_of_anchors(r, anchors, Vector2(-999, -999)):
				routes.append(r)
				placed = true
				break
		if not placed:
			return {}
	for _a in loose:
		var placed: bool = false
		for _try in 200:
			var c: Vector2 = Vector2(rng.randf_range(160.0, 560.0), rng.randf_range(260.0, 980.0))
			if _anchor_clear(c, routes, anchors):
				anchors.append(c)
				placed = true
				break
		if not placed:
			return {}
	# Flip the whole layout at random, so shapes face every way.
	var flip_x: bool = rng.randf() < 0.5
	var flip_y: bool = rng.randf() < 0.5
	# Colours, pins and rope types.
	var colors: Array[String] = COLOR_ORDER.slice(0, count)
	_shuffle(colors, rng)
	var ropes: Array = []
	for k in count:
		var pts: Array = []
		for v in routes[k]:
			pts.append(_flip(v, flip_x, flip_y))
		ropes.append({"color": colors[k], "route": pts, "pins": ["standard", "standard"], "type": "normal"})
	var anchor_list: Array = []
	for a in anchors:
		anchor_list.append(_flip(a, flip_x, flip_y))
	for rope in ropes:
		for pt in [rope["route"][0], rope["route"][-1]]:
			var slot_at: Vector2 = Vector2(pt[0], pt[1])
			if not LevelData.SLOT_AREA.has_point(slot_at):
				return {}
			for a in anchor_list:
				if Vector2(a[0], a[1]).distance_to(slot_at) < LevelData.SLOT_GAP:
					return {}
	var pin_types: Array[String] = []
	for t in p["types"]:
		if t != "elastic":
			pin_types.append(t)
	var ends: Array[Vector2i] = []
	for k in count:
		ends.append(Vector2i(k, 0))
		ends.append(Vector2i(k, 1))
	_shuffle(ends, rng)
	for e in mini(p["special_ends"], ends.size()):
		if pin_types.is_empty():
			break
		# The newest type gets the first ends, so an intro level's ends are all the new pin.
		var t: String = pin_types[0] if e < 2 or pin_types.size() == 1 else pin_types[e % pin_types.size()]
		ropes[ends[e].x]["pins"][ends[e].y] = t
	var elastic_left: int = p["elastic_ropes"]
	var order: Array = range(count)
	_shuffle(order, rng)
	for k in order:
		if elastic_left <= 0:
			break
		ropes[k]["type"] = "elastic"
		elastic_left -= 1
	return {"ropes": ropes, "anchors": anchor_list}


static func _flip(v: Vector2, flip_x: bool, flip_y: bool) -> Array:
	return [roundf(X_FLIP - v.x if flip_x else v.x), roundf(Y_FLIP - v.y if flip_y else v.y)]


## A wall of fixed pins from one side of the board, too tight to pass through, with one
## rope's two slots on opposite sides of it: the only way is round the wall's free end.
## Returns {route, anchors}.
static func _wall(rng: RandomNumberGenerator) -> Dictionary:
	var y: float = rng.randf_range(500.0, 740.0)
	var anchors: Array[Vector2] = []
	for k in rng.randi_range(6, 8):
		anchors.append(Vector2(55.0 + WALL_SPACING * float(k), y))
	var turn: float = anchors[-1].x + 80.0
	var a: Vector2 = Vector2(rng.randf_range(110.0, 200.0), y - rng.randf_range(170.0, 300.0))
	var b: Vector2 = Vector2(rng.randf_range(110.0, 200.0), y + rng.randf_range(170.0, 300.0))
	return {"route": PackedVector2Array([a, Vector2(turn, y - 90.0), Vector2(turn, y + 90.0), b]), "anchors": anchors}


## A rope hooked under a fixed pin: both ends above it, the rope dips round it. Returns
## {route, anchor}.
static func _hook(rng: RandomNumberGenerator) -> Dictionary:
	var c: Vector2 = Vector2(rng.randf_range(220.0, 500.0), rng.randf_range(480.0, 800.0))
	var left: float = rng.randf_range(90.0, 190.0)
	var right: float = rng.randf_range(90.0, 190.0)
	var up_l: float = rng.randf_range(190.0, 330.0)
	var up_r: float = rng.randf_range(190.0, 330.0)
	var dip: float = rng.randf_range(70.0, 100.0)
	var route: PackedVector2Array = PackedVector2Array([
		Vector2(c.x - left, c.y - up_l), Vector2(c.x - left * 0.75, c.y + dip * 0.2), Vector2(c.x - left * 0.35, c.y + dip),
		Vector2(c.x + right * 0.35, c.y + dip), Vector2(c.x + right * 0.75, c.y + dip * 0.2), Vector2(c.x + right, c.y - up_r)])
	return {"route": route, "anchor": c}


static func _random_route(kind: String, rng: RandomNumberGenerator) -> PackedVector2Array:
	var top: float = rng.randf_range(TOP_Y.x, TOP_Y.y)
	var bottom: float = rng.randf_range(BOTTOM_Y.x, BOTTOM_Y.y)
	match kind:
		"short":
			var y: float = rng.randf_range(TOP_Y.x, BOTTOM_Y.y)
			var x: float = rng.randf_range(X_RANGE.x, X_RANGE.y - 200.0)
			var w: float = rng.randf_range(170.0, 330.0)
			return PackedVector2Array([Vector2(x, y), Vector2(minf(x + w, X_RANGE.y), y + rng.randf_range(-120.0, 120.0))])
		"free":
			for _i in 50:
				var a: Vector2 = Vector2(rng.randf_range(X_RANGE.x, X_RANGE.y), rng.randf_range(TOP_Y.x, BOTTOM_Y.y))
				var b: Vector2 = Vector2(rng.randf_range(X_RANGE.x, X_RANGE.y), rng.randf_range(TOP_Y.x, BOTTOM_Y.y))
				if a.distance_to(b) > 260.0 and a.distance_to(b) < 700.0:
					return PackedVector2Array([a, b])
			return PackedVector2Array([Vector2(100, 400), Vector2(100, 800)])
		"curve":
			# An S or C bend: ends anywhere, with two bends in between.
			var a: Vector2 = Vector2(rng.randf_range(X_RANGE.x, X_RANGE.y), rng.randf_range(TOP_Y.x, TOP_Y.y + 200.0))
			var b: Vector2 = Vector2(rng.randf_range(X_RANGE.x, X_RANGE.y), rng.randf_range(BOTTOM_Y.x - 200.0, BOTTOM_Y.y))
			var side: float = 1.0 if rng.randf() < 0.5 else -1.0
			var m1: Vector2 = a.lerp(b, 0.33) + Vector2(side * rng.randf_range(60.0, 150.0), 0.0)
			var m2: Vector2 = a.lerp(b, 0.66) + Vector2(side * rng.randf_range(-150.0, 150.0), 0.0)
			return PackedVector2Array([a, m1.clamp(Vector2(X_RANGE.x, 0.0), Vector2(X_RANGE.y, 2000.0)),
				m2.clamp(Vector2(X_RANGE.x, 0.0), Vector2(X_RANGE.y, 2000.0)), b])
		"u":
			# Both ends on one side, the rope bends away and back: other ropes nest inside it.
			var x1: float = rng.randf_range(X_RANGE.x, X_RANGE.y - 220.0)
			var w: float = rng.randf_range(180.0, 300.0)
			var d: float = rng.randf_range(300.0, 650.0)
			var y0: float = top
			return PackedVector2Array([Vector2(x1, y0), Vector2(x1 + 20.0, y0 + d * 0.8), Vector2(x1 + w * 0.5, y0 + d),
				Vector2(x1 + w - 20.0, y0 + d * 0.8), Vector2(x1 + w, y0)])
		_:
			var x1: float = rng.randf_range(X_RANGE.x, X_RANGE.y)
			var x2: float = clampf(x1 + rng.randf_range(-160.0, 160.0), X_RANGE.x, X_RANGE.y)
			return PackedVector2Array([Vector2(x1, top), Vector2(x2, bottom)])


## True if `r` keeps clear of every route in `others` (no touching, slots apart).
static func _fits(r: PackedVector2Array, others: Array[PackedVector2Array], gap: float = ROUTE_GAP) -> bool:
	for o in others:
		if _route_distance(r, o) < gap:
			return false
		for end in [r[0], r[r.size() - 1]]:
			for oend in [o[0], o[o.size() - 1]]:
				if end.distance_to(oend) < SLOT_GAP:
					return false
	return true


## True if route `r` stays ANCHOR_GAP away from every fixed pin except `own` (the one it hooks).
static func _clear_of_anchors(r: PackedVector2Array, anchors: Array[Vector2], own: Vector2) -> bool:
	for a in anchors:
		if a != own and _point_route_distance(a, r) < ANCHOR_GAP:
			return false
	return true


## True if a fixed pin at `c` is clear of every route and of the other fixed pins.
static func _anchor_clear(c: Vector2, routes: Array[PackedVector2Array], anchors: Array[Vector2]) -> bool:
	for r in routes:
		# Its own hook route passes below it at ANCHOR_GAP or more; any other route must keep clear too.
		if _point_route_distance(c, r) < ANCHOR_GAP + 6.0:
			return false
	for a in anchors:
		if a.distance_to(c) < 140.0:
			return false
	return true


static func _point_route_distance(pt: Vector2, r: PackedVector2Array) -> float:
	var best: float = INF
	for i in range(1, r.size()):
		best = minf(best, Geometry2D.get_closest_point_to_segment(pt, r[i - 1], r[i]).distance_to(pt))
	return best


static func _route_distance(a: PackedVector2Array, b: PackedVector2Array) -> float:
	var best: float = INF
	for i in range(1, a.size()):
		for j in range(1, b.size()):
			if Geometry2D.segment_intersects_segment(a[i - 1], a[i], b[j - 1], b[j]) != null:
				return 0.0
			for pair in [[a[i - 1], b[j - 1], b[j]], [a[i], b[j - 1], b[j]], [b[j - 1], a[i - 1], a[i]], [b[j], a[i - 1], a[i]]]:
				var q: Vector2 = Geometry2D.get_closest_point_to_segment(pair[0], pair[1], pair[2])
				best = minf(best, q.distance_to(pair[0]))
	return best


static func _shuffle(arr: Array, rng: RandomNumberGenerator) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var t: Variant = arr[i]
		arr[i] = arr[j]
		arr[j] = t
