class_name LevelLadder
extends RefCounted
## The level ladder (roadmap 4.3/4.4): what each level number gets - rope count, which pin
## and rope types, which layout ideas, how many starting crossings - and a random solved
## layout for it. Used by tools/scramble_level.gd --ladder. Tune here, then regenerate.
##
## New ideas come one at a time, spaced out (design.md, level-generator skill):
## - a pin milestone every 15 levels (15 weight, 30 balloon, 45 sticky, 60 elastic rope;
##   75 and 90 wait for pin types #5/#6), a little easier, with 3 ropes;
## - the 3 levels after a milestone are easy and use the new type;
## - every 10th level (not a milestone) is a breather;
## - other new ideas (short ropes, free slots, more ropes, edge routes, mixing types) each
##   get their own level, never next to a milestone or another new idea.

const FIRST_GENERATED: int = 6
const LAST: int = 100
const MILESTONES: Dictionary = {15: "weight", 30: "balloon", 45: "sticky", 60: "elastic", 75: "tbd5", 90: "tbd6"}
## Level where each layout or count idea first appears.
const IDEAS: Dictionary = {
	6: "short ropes (two slots on the same side)",
	11: "slots anywhere (sides and middle)",
	22: "5 ropes",
	26: "a rope routed round the board edge",
	37: "weight and balloon pins together",
	52: "6 ropes",
	67: "every pin type mixed",
}
const COLOR_ORDER: Array[String] = ["red", "blue", "green", "yellow", "purple", "orange"]
const TOP_Y: Vector2 = Vector2(150, 260)
const BOTTOM_Y: Vector2 = Vector2(980, 1090)
const X_RANGE: Vector2 = Vector2(80, 640)
## Minimum gap between two solved routes, and between a slot and another route.
const ROUTE_GAP: float = 120.0
const SLOT_GAP: float = 90.0


## The plan for level `n`: {ropes, types: Array[String] (special pin types in use, newest
## first), special_ends, elastic_ropes, short, free, edge, crossings: [lo, hi], difficulty,
## milestone: String ("" if none), idea: String ("" if none), breather: bool}.
static func plan(n: int) -> Dictionary:
	var p: Dictionary = {"ropes": 3, "types": [], "special_ends": 0, "elastic_ropes": 0, "short": n >= 6,
		"free": n >= 11, "edge": n >= 26, "milestone": MILESTONES.get(n, ""), "idea": IDEAS.get(n, ""),
		"breather": n % 10 == 0 and not MILESTONES.has(n)}
	# Rope count.
	var ropes: int = 3
	if n >= 8:
		ropes = 4
	if n >= 22:
		ropes = 5
	if n >= 52:
		ropes = 6
	# Pin and rope types unlocked so far (newest first).
	var unlocked: Array[String] = []
	for m in [60, 45, 30, 15]:
		if n >= m:
			unlocked.append(MILESTONES[m])
	var since: int = n - _last_milestone(n)
	var newest: String = unlocked[0] if not unlocked.is_empty() else ""
	if p["milestone"] != "":
		ropes = 3
	elif since >= 1 and since <= 3 and newest != "":
		ropes = maxi(ropes - 1, 3)
	if p["breather"]:
		ropes = maxi(ropes - 1, 3)
	p["ropes"] = ropes
	# Which types this level uses: the newest one from its milestone on; older ones join
	# from the "mixed" ideas (37: weight+balloon, 67: all).
	var types: Array[String] = []
	if newest != "" and newest != "tbd5" and newest != "tbd6":
		types.append(newest)
	if n >= 37 and n < 45 and not types.has("weight"):
		types.append("weight")
	if n >= 67:
		for t in ["weight", "balloon", "sticky", "elastic"]:
			if not types.has(t) and n % 3 == ["weight", "balloon", "sticky", "elastic"].find(t) % 3:
				types.append(t)
	if n >= 45 and n < 67 and n % 4 == 0 and since > 3 and p["idea"] == "" and not types.has("weight"):
		types.append("weight")  # an old friend now and then, never on a level with something new
	if p["milestone"] != "":
		# A milestone shows only its own new type (none yet for the #5/#6 placeholders).
		types.clear()
		if not p["milestone"].begins_with("tbd"):
			types.append(p["milestone"])
	p["types"] = types
	var pin_types: int = 0
	for t in types:
		if t != "elastic":
			pin_types += 1
	if p["milestone"] in ["weight", "balloon", "sticky"]:
		p["special_ends"] = 2
	elif pin_types > 0:
		p["special_ends"] = clampi(1 + since / 6, 1, 3) + (1 if pin_types > 1 else 0)
	if types.has("elastic"):
		p["elastic_ropes"] = 1 if p["milestone"] == "elastic" or since <= 3 or n >= 67 else 1 + int(n % 2 == 0)
	# Starting crossings: rises slowly with the level; easier on milestones, the levels
	# right after them and breathers.
	# Low on purpose: with over-only ropes, denser tangles rarely scramble to a solvable level.
	var lo: int = clampi(int(round(2.0 + 0.05 * float(n))), 3, ropes + 1)
	if p["milestone"] != "":
		lo = 3
	elif since >= 1 and since <= 3 and newest != "":
		lo = maxi(lo - 3, 3)
	elif p["breather"]:
		lo = maxi(lo - 2, 3)
	p["crossings"] = [lo, lo + 3]
	# Past level 60 the ropes and pins are what make levels hard: 8+ crossings on 5-6 ropes almost
	# never scramble to a solvable level (about 1 in 100 tries; 3 crossings about 1 in 5).
	if n > 60:
		p["crossings"] = [3, 7]
	p["difficulty"] = clampi(1 + n / 10, 1, 10)
	if p["breather"] or (since >= 1 and since <= 3):
		p["difficulty"] = maxi(p["difficulty"] - 1, 1)
	# No new layout idea at a milestone or the levels right after one.
	return p


static func _last_milestone(n: int) -> int:
	var last: int = -100
	for m in MILESTONES:
		if m <= n and m > last:
			last = m
	return last


## Star times [3-star, 2-star] (seconds) for a level: more ropes and crossings, more time.
static func star_times(ropes: int, crossings: int) -> Array[float]:
	var three: float = snappedf(20.0 + 9.0 * float(crossings) + 8.0 * float(ropes), 5.0)
	return [three, three * 2.0]


## A random solved layout for plan `p`: a recipe for scramble_level.gd {ropes: [{color,
## route, pins, type}]}, or {} if no layout fitted (try another seed).
static func layout(p: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	# Arranging is cheap (no physics): try many arrangements before giving up on a seed.
	for _attempt in 60:
		var out: Dictionary = _try_layout(p, rng)
		if not out.is_empty():
			return out
	return {}


static func _try_layout(p: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var routes: Array[PackedVector2Array] = []
	var count: int = p["ropes"]
	# Which kinds of rope: mostly long top-to-bottom ones, some short ones, free ones and an
	# edge-routed one once those ideas are in.
	var kinds: Array[String] = []
	for k in count:
		kinds.append("long")
	var extra: Array[String] = []
	if p["short"]:
		extra.append("short")
	if p["free"]:
		extra.append("free")
	if p["edge"] and rng.randf() < 0.5:
		kinds[0] = "edge"
	# The level that introduces an idea always shows it.
	if p["idea"].begins_with("short"):
		kinds[count - 1] = "short"
	elif p["idea"].begins_with("slots anywhere"):
		kinds[count - 1] = "free"
	elif p["idea"].begins_with("a rope routed"):
		kinds[0] = "edge"
	elif not extra.is_empty():
		var swaps: int = rng.randi_range(0, mini(2, count - 2))
		for _s in swaps:
			kinds[rng.randi_range(1, count - 1)] = extra[rng.randi_range(0, extra.size() - 1)]
	# Long ropes get evenly spread lanes (jittered), so 5-6 ropes still fit side by side.
	var long_count: int = kinds.count("long")
	var lane: int = 0
	var gap: float = ROUTE_GAP if count <= 4 else (ROUTE_GAP - 20.0 if count == 5 else ROUTE_GAP - 35.0)
	if kinds.has("edge"):
		gap = ROUTE_GAP - 35.0
	var lanes: Vector2 = X_RANGE
	for kind in kinds:
		var placed: bool = false
		var lane_x: float = -1.0
		if kind == "long":
			lane_x = lanes.x + (float(lane) + 0.5) * (lanes.y - lanes.x) / float(long_count)
			lane += 1
		for _try in 400:
			var r: PackedVector2Array = _random_route(kind, rng)
			if lane_x >= 0.0:
				var x1: float = lane_x + rng.randf_range(-22.0, 22.0)
				r = PackedVector2Array([Vector2(x1, r[0].y), Vector2(clampf(x1 + rng.randf_range(-40.0, 40.0), X_RANGE.x, X_RANGE.y), r[1].y)])
			if _fits(r, routes, gap):
				if kind == "edge":
					# The edge rope takes one side; the long ropes share what's left.
					if r[1].x < r[0].x:
						lanes.x = r[0].x + 40.0
					else:
						lanes.y = r[0].x - 40.0
				routes.append(r)
				placed = true
				break
		if not placed:
			return {}
	# Colours, pins and rope types.
	var colors: Array[String] = COLOR_ORDER.slice(0, count)
	_shuffle(colors, rng)
	var ropes: Array = []
	for k in count:
		var pts: Array = []
		for v in routes[k]:
			pts.append([roundf(v.x), roundf(v.y)])
		ropes.append({"color": colors[k], "route": pts, "pins": ["standard", "standard"], "type": "normal"})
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
		# The newest type gets the first ends, so a milestone's ends are all the new pin.
		var t: String = pin_types[0] if e < 2 or pin_types.size() == 1 else pin_types[e % pin_types.size()]
		ropes[ends[e].x]["pins"][ends[e].y] = t
	var elastic_left: int = p["elastic_ropes"]
	var order: Array = range(count)
	_shuffle(order, rng)
	for k in order:
		if elastic_left <= 0:
			break
		if ropes[k]["pins"] == ["standard", "standard"]:
			ropes[k]["type"] = "elastic"
			elastic_left -= 1
	return {"ropes": ropes}


static func _random_route(kind: String, rng: RandomNumberGenerator) -> PackedVector2Array:
	var top: float = rng.randf_range(TOP_Y.x, TOP_Y.y)
	var bottom: float = rng.randf_range(BOTTOM_Y.x, BOTTOM_Y.y)
	match kind:
		"short":
			var y: float = top if rng.randf() < 0.5 else bottom
			var x: float = rng.randf_range(X_RANGE.x, X_RANGE.y - 200.0)
			var w: float = rng.randf_range(170.0, 330.0)
			return PackedVector2Array([Vector2(x, y), Vector2(minf(x + w, X_RANGE.y), y + rng.randf_range(-40.0, 40.0))])
		"free":
			for _i in 50:
				var a: Vector2 = Vector2(rng.randf_range(X_RANGE.x, X_RANGE.y), rng.randf_range(TOP_Y.x, BOTTOM_Y.y))
				var b: Vector2 = Vector2(rng.randf_range(X_RANGE.x, X_RANGE.y), rng.randf_range(TOP_Y.x, BOTTOM_Y.y))
				if a.distance_to(b) > 260.0 and a.distance_to(b) < 700.0:
					return PackedVector2Array([a, b])
			return PackedVector2Array([Vector2(100, 400), Vector2(100, 800)])
		"edge":
			var left: bool = rng.randf() < 0.5
			var ex: float = 70.0 if left else 650.0
			var inward: float = 1.0 if left else -1.0
			return PackedVector2Array([Vector2(ex + inward * rng.randf_range(90.0, 120.0), top), Vector2(ex, top + 130.0),
				Vector2(ex, bottom - 130.0), Vector2(ex + inward * rng.randf_range(90.0, 120.0), bottom)])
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
