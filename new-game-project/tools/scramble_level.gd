extends SceneTree
## Level authoring tool (hand-made levels, roadmap 2.5). Lays out a solved board, drags pins
## over other ropes in the simulation (a scramble), and saves the tangled result as a level
## file. The solution saved with it is the scramble undone: each dragged end pulled back over
## the ropes it crossed, in reverse order, into its slot. Every candidate is reloaded from the
## file and its solution replayed; only levels that really solve are kept.
## The scramble is random from a seed: seeds are tried in order until a candidate has the
## recipe's crossing count, loads back identically and solves. The seed is saved in the file.
## Run: godot --headless --path new-game-project -s res://tools/scramble_level.gd -- --level=2
## Options: --seed=<first seed to try>, --tries=<n>, --verbose, --shot=<png> (without --headless).
## Never overwrites a level file with "hand_edited": true unless --force is given.

const DT: float = 1.0 / 60.0
const FRAMES_PER_WAYPOINT: int = 30
## Pins must start at least this far apart, so each is easy to grab (a pin is 52 px wide).
const MIN_PIN_GAP: float = 56.0

## Each recipe: ropes, each with its solved route [[x, y], ...] - the first and last points
## are its two slots, and the points between let it bend (round the board edge, say). The
## rope's length is the route's length times Level.ROPE_SLACK, "pins" optionally gives
## its two pin types (default standard) and "type" its rope type ("normal" or "elastic"). Also: star times,
## difficulty and the wanted number of starting crossings [min, max]. Every pin end is
## dragged once in the scramble, in random order, across another rope.
## A designed puzzle also has "moves": the scramble is exactly these drags, [rope, end (0 or
## 1), [waypoints]], and the solution is each of them walked back. Its ropes may give
## "slack" (length over route, default Level.ROPE_SLACK) and it may have "anchors".
const RECIPES: Dictionary = {
	# Designed samples (17 Dec): a wrap round a wall of fixed pins, and a braid.
	101: {"star_times": [45, 90], "difficulty": 2, "crossings": [1, 9],
		"anchors": [[55, 620], [107, 620], [159, 620], [211, 620], [263, 620], [315, 620], [367, 620]],
		"ropes": [
			{"color": "red", "route": [[130, 360], [405, 598], [405, 642], [130, 880]]},
			{"color": "blue", "route": [[470, 760], [620, 330]], "slack": 1.2},
		],
		"moves": [[0, 1, [[520, 820], [600, 520], [600, 300]]], [1, 1, [[540, 280], [420, 250]]]]},
	102: {"star_times": [60, 120], "difficulty": 3, "crossings": [3, 9], "ropes": [
			{"color": "blue", "route": [[170, 250], [170, 990]], "slack": 1.14},
			{"color": "yellow", "route": [[330, 250], [330, 990]], "slack": 1.14},
		],
		"moves": [[0, 1, [[330, 880], [460, 990]]], [1, 1, [[440, 860], [580, 970]]], [0, 1, [[560, 850], [660, 940]]]]},
	2: {"star_times": [75, 150], "difficulty": 2, "crossings": [4, 6], "ropes": [
		{"color": "red", "route": [[150, 180], [420, 180]]},
		{"color": "blue", "route": [[600, 180], [600, 1060]]},
		{"color": "green", "route": [[150, 640], [420, 1060]]},
	]},
	3: {"star_times": [90, 180], "difficulty": 3, "crossings": [5, 7], "ropes": [
		{"color": "red", "route": [[130, 180], [130, 1060]]},
		{"color": "blue", "route": [[300, 180], [560, 180]]},
		{"color": "yellow", "route": [[640, 330], [640, 1060]]},
		{"color": "green", "route": [[300, 1060], [480, 700]]},
	]},
	4: {"star_times": [120, 240], "difficulty": 4, "crossings": [7, 10], "ropes": [
		{"color": "blue", "route": [[240, 180], [70, 300], [70, 940], [240, 1060]]},
		{"color": "red", "route": [[400, 180], [400, 1060]]},
		{"color": "green", "route": [[560, 180], [650, 620]]},
		{"color": "yellow", "route": [[650, 760], [560, 1060]]},
	]},
	5: {"star_times": [150, 300], "difficulty": 5, "crossings": [7, 9], "ropes": [
		{"color": "red", "route": [[120, 180], [330, 180]]},
		{"color": "blue", "route": [[480, 180], [650, 300], [650, 940], [480, 1060]]},
		{"color": "green", "route": [[120, 330], [120, 1060]]},
		{"color": "yellow", "route": [[270, 440], [330, 1060]]},
		{"color": "purple", "route": [[420, 480], [520, 820]]},
	]},
}

var level: Level
var _args: Dictionary = {}


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		var kv: PackedStringArray = arg.trim_prefix("--").split("=", true, 1)
		_args[kv[0]] = kv[1] if kv.size() > 1 else "true"
	PlaytestLog.path = ""
	level = (load("res://scenes/level.tscn") as PackedScene).instantiate() as Level
	root.add_child(level)


var _frame: int = 0
var _ok: bool = false


func _process(_delta: float) -> bool:
	_frame += 1
	if _frame == 1:
		level.set_physics_process(false)
		if _args.has("verify"):
			# Runs the generator's own solve check on an existing level (on a copy; nothing is overwritten).
			var n: int = int(_args["verify"])
			var tmp: String = "user://verify_%03d.json" % n
			DirAccess.copy_absolute(ProjectSettings.globalize_path("res://levels/level_%03d.json" % n), ProjectSettings.globalize_path(tmp))
			print("verify level %d: %s" % [n, _verify(n, tmp)])
			_ok = true
		elif _args.has("ladder"):
			_ok = _ladder(int(_args.get("from", str(LevelLadder.FIRST_GENERATED))), int(_args.get("to", str(LevelLadder.LAST))))
		else:
			_ok = _author(int(_args.get("level", "0")))
		if not _args.has("shot"):
			quit(0 if _ok else 1)
	elif _frame == 4 and _args.has("shot"):
		root.get_texture().get_image().save_png(_args["shot"])
		quit(0 if _ok else 1)
	return false


func _author(number: int) -> bool:
	if not RECIPES.has(number):
		push_error("no recipe for level %d" % number)
		return false
	var recipe: Dictionary = RECIPES[number]
	var path: String = "res://levels/level_%03d.json" % number
	if FileAccess.file_exists(path) and LevelData.from_file(path).hand_edited and not _args.has("force"):
		push_error("%s is hand_edited; pass --force to overwrite" % path)
		return false
	var first: int = int(_args.get("seed", "1"))
	var tries: int = int(_args.get("tries", "40"))
	var want: Array = recipe["crossings"]
	for seed in range(first, first + tries):
		var data: LevelData = _scramble(number, recipe, seed)
		var n: int = data.crossings.size()
		if n < int(want[0]) or n > int(want[1]):
			print("  seed %d: %d crossings, want %d-%d" % [seed, n, want[0], want[1]])
			continue
		var err: Error = data.save(ProjectSettings.globalize_path(path))
		if err != OK:
			push_error("can't write %s (%d)" % [path, err])
			return false
		var result: String = _verify(number, path)
		print("  seed %d: %d crossings, %s" % [seed, n, result])
		if result.begins_with("solves"):
			print("level %d: %d ropes, %d crossings, seed %d -> %s" % [number, data.ropes.size(), n, seed, path])
			return true
	push_error("no seed in %d..%d worked for level %d" % [first, first + tries - 1, number])
	return false


## Ladder mode (roadmap 4.4): makes levels `from`..`to` from LevelLadder's plan - a random
## solved layout per seed, scrambled, kept if its crossing count is in the plan's window
## and it reloads and solves. Skips existing files unless --redo; never touches hand-edited
## ones. Returns false if any level found no seed.
func _ladder(from: int, to: int) -> bool:
	var all_ok: bool = true
	var tries: int = int(_args.get("tries", "60"))
	for number in range(from, to + 1):
		if _args.has("mod") and number % 10 != int(_args["mod"]):
			continue  # --mod=k: only levels ending in k, so parallel runs split the ladder evenly
		var path: String = "res://levels/level_%03d.json" % number
		if FileAccess.file_exists(path):
			if LevelData.from_file(path).hand_edited or not _args.has("redo"):
				continue
		var p: Dictionary = LevelLadder.plan(number)
		var want: Array = p["crossings"]
		var done: bool = false
		for t in tries:
			var seed: int = number * 1000 + t + int(_args.get("seed", "0"))
			var rng: RandomNumberGenerator = RandomNumberGenerator.new()
			rng.seed = seed
			var recipe: Dictionary = LevelLadder.layout(p, rng)
			if recipe.is_empty():
				print("  level %d seed %d: no layout fits" % [number, seed])
				continue
			recipe["difficulty"] = p["difficulty"]
			recipe["crossings"] = want
			recipe["star_times"] = [60, 120]
			var data: LevelData = _scramble(number, recipe, seed)
			if data == null:
				print("  level %d seed %d: solved layout isn't clean" % [number, seed])
				continue
			var n: int = data.crossings.size()
			if n < maxi(3, int(want[0]) - 2) or n > int(want[1]) + 3:
				print("  level %d seed %d: %d crossings, want %d-%d" % [number, seed, n, want[0], want[1]])
				continue
			var st: Array[float] = LevelLadder.star_times(data.ropes.size(), n)
			data.star_times = st
			data.hand_edited = false
			data.generator = "scramble_level.gd --ladder (LevelLadder)"
			var tmp: String = "user://ladder_%03d.json" % number
			if data.save(ProjectSettings.globalize_path(tmp)) != OK:
				push_error("can't write %s" % tmp)
				return false
			var result: String = _verify(number, tmp)
			print("  level %d seed %d: %d crossings, %s" % [number, seed, n, result])
			if result.begins_with("solves"):
				DirAccess.copy_absolute(ProjectSettings.globalize_path(tmp), ProjectSettings.globalize_path(path))
				DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp))
				var kinds: PackedStringArray = PackedStringArray()
				for r in data.ropes:
					kinds.append("%s%s%s" % [r["color"], "" if r["pins"] == PackedStringArray(["standard", "standard"]) else str(Array(r["pins"])), " elastic" if r["type"] == "elastic" else ""])
				print("level %d: %d ropes, %d crossings, seed %d [%s]%s" % [number, data.ropes.size(), n, seed, ", ".join(kinds),
					"" if p["idea"] == "" else " NEW: " + p["idea"]])
				done = true
				break
			DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp))
		if not done:
			push_error("level %d: no seed worked in %d tries" % [number, tries])
			all_ok = false
	return all_ok


## Builds the solved board, scrambles it with `seed`, and returns the tangled level, or
## null if the solved board isn't clean (ropes crossing before any move).
func _scramble(number: int, recipe: Dictionary, seed: int) -> LevelData:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed
	var ropes: Array = recipe["ropes"]
	var slot_list: Array[Dictionary] = []
	var slot_data: Array[Dictionary] = []
	var specs: Array[Dictionary] = []
	var lengths: Array[float] = []
	var ends: Array[Vector2i] = []
	for k in ropes.size():
		var route: PackedVector2Array = _route(ropes[k])
		var color: Color = LevelData.COLORS[ropes[k]["color"]]
		for at in [route[0], route[route.size() - 1]]:
			slot_list.append({"color": color, "at": at})
			slot_data.append({"color": ropes[k]["color"], "at": at})
		var is_elastic: bool = ropes[k].get("type", "normal") == "elastic"
		# An elastic rope is laid stretched along its route (Level.build_from_specs sets its shorter rest length).
		var length: float = _path_length(route) * (1.0 if is_elastic else float(ropes[k].get("slack", Level.ROPE_SLACK)))
		lengths.append(length)
		var pins: PackedStringArray = PackedStringArray(ropes[k].get("pins", ["standard", "standard"]))
		specs.append({"color": color, "path": route if is_elastic else _with_slack(route, length), "height": 1.0, "pins": pins,
			"elastic": is_elastic})
		ends.append(Vector2i(k, 0))
		ends.append(Vector2i(k, 1))
	var anchors: PackedVector2Array = PackedVector2Array()
	for a in recipe.get("anchors", []):
		anchors.append(Vector2(a[0], a[1]))
	level.build_slots(slot_list)
	level.build_from_specs(specs, [] as Array[Dictionary], anchors)
	_steps(60)
	var world: RopeWorld = level.world
	if not world.crossings.is_empty():
		return null

	# Every end dragged once, in random order: 150-350 px in a random direction.
	var solution: Array[Dictionary] = []
	var area: Rect2 = LevelData.SLOT_AREA
	# Aim for a crossing count inside the recipe's window: each move's spot is picked to
	# use about its share of what's left (estimated by how many rope segments the drag
	# line crosses).
	var goal: int = -1
	if recipe.has("crossings"):
		goal = rng.randi_range(int(recipe["crossings"][0]), int(recipe["crossings"][1]))
	var scripted: Array = recipe.get("moves", [])
	for move in scripted:
		var moved_rope: Rope = world.ropes[move[0]]
		var moved_pin: Pin = moved_rope.pin_start if move[1] == 0 else moved_rope.pin_end
		var way: PackedVector2Array = PackedVector2Array()
		for w in move[2]:
			way.append(Vector2(w[0], w[1]))
		var back: PackedVector2Array = way.slice(0, way.size() - 1)
		back.reverse()
		var home: PackedVector2Array = _route(ropes[move[0]])
		back.append(home[0] if move[1] == 0 else home[home.size() - 1])
		_drag(moved_pin, way, false)
		_steps(60)
		_trace("move rope %d end %d" % [move[0], move[1]], _names(ropes))
		solution.push_front({"rope": move[0], "end": move[1], "path": back})
	if not scripted.is_empty():
		ends.clear()
		goal = -1
	var all_ends: Array[Vector2i] = ends.duplicate()
	var refills: int = 0
	while true:
		if ends.is_empty():
			# Under the window: move every end once more (at most twice), tangling it further.
			if goal >= 0 and world.crossings.size() < int(recipe["crossings"][0]) and refills < 2:
				refills += 1
				ends = all_ends.duplicate()
			else:
				break
		var pick: Vector2i = ends[rng.randi_range(0, ends.size() - 1)]
		ends.erase(pick)
		var rope: Rope = world.ropes[pick.x]
		var pin: Pin = rope.pin_start if pick.y == 0 else rope.pin_end
		var from: Vector2 = pin.position
		# Across another rope, somewhere the rope can reach, at least 150 px away, clear of slots.
		var anchor: Vector2 = world.other_pin(pin).position
		var target: Vector2 = from
		# Several valid spots; the one farthest from the other pins wins, so the tangle
		# spreads over the board instead of bunching into one corner.
		var best_score: float = INF
		var found: int = 0
		var share: float = 0.0
		if goal >= 0:
			share = float(goal - world.crossings.size()) / float(ends.size() + 1)
		# Tangled enough already: the remaining pins only get a short move off their slot that
		# crosses nothing. Every extra crossing move is another one the solution has to undo,
		# and each is a chance the replay doesn't come out clean.
		var enough: bool = goal >= 0 and world.crossings.size() >= goal
		for _try in 400:
			if found >= 14:
				break
			# Across another rope: a point on it, then past it on the side away from the pin.
			var other: Rope = world.ropes[rng.randi_range(0, world.ropes.size() - 1)]
			if other == rope:
				continue
			var i: int = rng.randi_range(other.point_count() / 5, other.point_count() * 4 / 5)
			var on: Vector2 = other.points[i]
			var n: Vector2 = (other.points[mini(i + 1, other.point_count() - 1)] - other.points[maxi(i - 1, 0)]).normalized().orthogonal()
			if n.dot(from - on) > 0.0:
				n = -n
			var t: Vector2 = on + n * rng.randf_range(60.0, 160.0)
			if enough:
				t = from + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(75.0, 140.0)
			if not area.has_point(t) or t.distance_to(from) < (70.0 if enough else 150.0) or t.distance_to(anchor) > rope.rest_length * (Rope.ELASTIC_MAX_STRETCH if rope.elastic else 1.0) * 0.85:
				continue
			var on_stud: bool = false
			for stud in anchors:
				if stud.distance_to(t) < 90.0:
					on_stud = true
			if on_stud:
				continue
			var on_slot: bool = false
			for sl in slot_list:
				if (sl["at"] as Vector2).distance_to(t) < Slot.SNAP_RADIUS + 20.0:
					on_slot = true
			var spread: float = INF
			for other_pin in world.pins:
				if other_pin != pin:
					spread = minf(spread, other_pin.position.distance_to(t))
			# A margin over MIN_PIN_GAP: pins can drift a little after the drop.
			if not on_slot and spread >= MIN_PIN_GAP + 20.0:
				found += 1
				var score: float = -minf(spread, 220.0)
				if enough:
					score += float(_line_crossings(world, rope, from, t)) * 1000.0
				elif goal >= 0:
					score += absf(float(_line_crossings(world, rope, from, t)) - share) * 120.0
				if score < best_score:
					best_score = score
					target = t
		var mid: Vector2 = from.lerp(target, 0.5)
		if not enough:
			mid += Vector2(rng.randf_range(-60.0, 60.0), rng.randf_range(-60.0, 60.0))
		_drag(pin, PackedVector2Array([mid, target]), false)
		_steps(60)
		# Already far past the window: the rest only adds crossings. Stop this try early.
		if goal >= 0 and world.crossings.size() > int(recipe["crossings"][1]) + 3:
			return null

		_trace("scramble rope %d end %d" % [pick.x, pick.y], _names(ropes))
		var route: PackedVector2Array = _route(ropes[pick.x])
		var slot_at: Vector2 = route[0] if pick.y == 0 else route[route.size() - 1]
		solution.push_front({"rope": pick.x, "end": pick.y, "path": PackedVector2Array([mid, slot_at])})
	# A pin left on a slot or bunched against another pin (a taut rope stopped it short) is
	# moved to a spot that is clear of every slot and pin, trying a ring of directions at
	# growing distances. Up to 3 sweeps, since moving one pin can crowd another.
	for _sweep in (3 if scripted.is_empty() else 0):
		var moved: bool = false
		for pin in world.pins:
			if _pin_clear(pin, slot_list):
				continue
			moved = true
			var offset: float = rng.randf() * TAU
			var fixed: bool = false
			for radius in [70.0, 110.0, 150.0]:
				for d in 12:
					var target2: Vector2 = (pin.position + Vector2.from_angle(offset + TAU * d / 12.0) * radius).clamp(area.position, area.end)
					_drag(pin, PackedVector2Array([target2]), false)
					if _pin_clear(pin, slot_list):
						fixed = true
						break
				if fixed:
					break
		if not moved:
			break
	_settle()

	var data: LevelData = LevelData.new()
	data.id = "level_%03d" % number
	data.seed = seed
	data.hand_edited = true
	data.generator = "scramble_level.gd"
	data.difficulty = recipe["difficulty"]
	data.star_times = [float(recipe["star_times"][0]), float(recipe["star_times"][1])] as Array[float]
	data.slots = slot_data
	data.anchors = anchors
	for k in world.ropes.size():
		var rope: Rope = world.ropes[k]
		# Every point, so the level reloads with exactly the same crossings.
		data.ropes.append({"color": ropes[k]["color"], "path": rope.points.duplicate(), "length": rope.rest_length,
			"pins": PackedStringArray(ropes[k].get("pins", ["standard", "standard"])), "type": ropes[k].get("type", "normal")})
	for c in world.crossings:
		data.crossings.append({"over": world.ropes.find(c.top), "under": world.ropes.find(c.bottom()), "at": c.point})
	data.solution = solution
	return data


## True if `pin` is clear of every slot and every other pin, with a margin for drift.
func _pin_clear(pin: Pin, slot_list: Array[Dictionary]) -> bool:
	for sl in slot_list:
		if (sl["at"] as Vector2).distance_to(pin.position) < Slot.SNAP_RADIUS + 16.0 and sl["color"] == pin.color:
			return false
	for other in level.world.pins:
		if other != pin and other.position.distance_to(pin.position) < MIN_PIN_GAP + 10.0:
			return false
	return true


## How many segments of other ropes the straight line a..b crosses (a cheap guess at
## how many crossings dragging `rope`'s end from a to b makes).
func _line_crossings(world: RopeWorld, rope: Rope, a: Vector2, b: Vector2) -> int:
	var n: int = 0
	for other in world.ropes:
		if other == rope:
			continue
		var pts: PackedVector2Array = other.points
		for i in range(1, pts.size()):
			if Geometry2D.segment_intersects_segment(a, b, pts[i - 1], pts[i]) != null:
				n += 1
	return n


func _route(r: Dictionary) -> PackedVector2Array:
	var route: PackedVector2Array = PackedVector2Array()
	for p in r["route"]:
		route.append(Vector2(p[0], p[1]))
	return route


func _names(ropes: Array) -> PackedStringArray:
	var names: PackedStringArray = PackedStringArray()
	for r in ropes:
		names.append(r["color"])
	return names


func _path_length(path: PackedVector2Array) -> float:
	var total: float = 0.0
	for i in range(1, path.size()):
		total += path[i - 1].distance_to(path[i])
	return total


## `route` resampled, with gentle sideways waves so its length is `length`: the solved rope has its slack, and its ends stay on its slots.
func _with_slack(route: PackedVector2Array, length: float) -> PackedVector2Array:
	var total: float = _path_length(route)
	var n: int = maxi(8, int(total / 20.0))
	var base: PackedVector2Array = PackedVector2Array()
	var normals: PackedVector2Array = PackedVector2Array()
	for s in n + 1:
		var d: float = total * s / n
		var acc: float = 0.0
		for i in range(1, route.size()):
			var seg: float = route[i - 1].distance_to(route[i])
			if acc + seg >= d - 0.001 or i == route.size() - 1:
				var t: float = clampf((d - acc) / maxf(seg, 0.001), 0.0, 1.0)
				base.append(route[i - 1].lerp(route[i], t))
				normals.append((route[i] - route[i - 1]).normalized().orthogonal())
				break
			acc += seg
	if normals[n / 2].dot(Level.VIEW_SIZE * 0.5 - base[n / 2]) < 0.0:
		for i in normals.size():
			normals[i] = -normals[i]
	# Several small waves (about one per 220 px) rather than one big bulge, so a solved rope
	# keeps close to its route and clear of its neighbours.
	var humps: float = float(maxi(1, int(round(total / 220.0))))
	var lo: float = 0.0
	var hi: float = 300.0
	var out: PackedVector2Array = base
	for _i in 30:
		var amp: float = (lo + hi) * 0.5
		out = PackedVector2Array()
		for s in n + 1:
			out.append(base[s] + normals[s] * amp * sin(PI * humps * float(s) / float(n)))
		if _path_length(out) < length:
			lo = amp
		else:
			hi = amp
	return out


## Reloads the saved file and replays its solution: "solves", or why not. If the reload
## finds slightly different crossings (ropes resting exactly in contact), the file's
## crossing list is rewritten from the reload and checked again. If one pass of the
## solution leaves crossings, it is replayed again (up to 3 passes) and the saved solution
## becomes all of them - each pass pulls ends back the way they came, which clears what
## a pass before missed.
func _verify(number: int, path: String) -> String:
	var loaded: LevelData = LevelData.from_file(path)
	var world: RopeWorld = level.world
	level.level_index = number - 1
	level.apply_level_data(loaded)
	_steps(30)
	if world.crossings.size() != loaded.crossings.size():
		loaded.crossings.clear()
		for c in world.crossings:
			loaded.crossings.append({"over": world.ropes.find(c.top), "under": world.ropes.find(c.bottom()), "at": c.point})
		loaded.save(ProjectSettings.globalize_path(path))
		loaded = LevelData.from_file(path)
		level.apply_level_data(loaded)
		_steps(30)
		if world.crossings.size() != loaded.crossings.size():
			return "reloads with %d crossings, not %d" % [world.crossings.size(), loaded.crossings.size()]
	if loaded.crossings.size() < (1 if RECIPES.has(number) else 2):
		return "only %d crossings after reload" % loaded.crossings.size()
	for pin in world.pins:
		for slot in level.slots:
			if slot.color == pin.color and pin.position.distance_to(slot.position) < Slot.SNAP_RADIUS:
				return "a pin starts in a slot of its colour"
		for other in world.pins:
			if other != pin and other.position.distance_to(pin.position) < MIN_PIN_GAP:
				return "pins start bunched (%.0f px apart)" % other.position.distance_to(pin.position)
	var names: PackedStringArray = PackedStringArray()
	for r in loaded.ropes:
		names.append(r["color"])
	var one_pass: Array[Dictionary] = loaded.solution.duplicate()
	var passes: int = 0
	var solved: bool = false
	while passes < 3 and not solved:
		passes += 1
		for step in one_pass:
			var r: Rope = world.ropes[step["rope"]]
			_drag(r.pin_start if step["end"] == 0 else r.pin_end, step["path"], true)
			_settle()
			_trace("solve rope %d end %d" % [step["rope"], step["end"]], names)
		_settle()
		solved = level.is_solved()
	var left: int = world.crossings.size()
	if solved and passes > 1:
		var full: Array[Dictionary] = []
		for _p in passes:
			full.append_array(one_pass)
		loaded.solution = full
		loaded.save(ProjectSettings.globalize_path(path))
		# The longer solution must solve from a fresh load too.
		level.apply_level_data(LevelData.from_file(path))
		_steps(30)
		for step in full:
			var r: Rope = world.ropes[step["rope"]]
			_drag(r.pin_start if step["end"] == 0 else r.pin_end, step["path"], true)
			_settle()
		_settle()
		solved = level.is_solved()
		left = world.crossings.size()
	level.apply_level_data(loaded)
	_steps(30)
	if not solved:
		return "solution leaves %d crossings" % left
	# The check that matters: a brand-new Level (as the game and the smoke test have) and the
	# stored solution replayed on it. Leftover state in this long-lived Level can hide a failure.
	var used: Level = level
	level = (load("res://scenes/level.tscn") as PackedScene).instantiate() as Level
	root.add_child(level)
	level.set_physics_process(false)
	level.level_index = number - 1
	level.apply_level_data(LevelData.from_file(path))
	_steps(30)
	for step in loaded.solution:
		var r: Rope = level.world.ropes[step["rope"]]
		_drag(r.pin_start if step["end"] == 0 else r.pin_end, step["path"], true)
		_settle()
		if _args.has("verbose"):
			print("  step rope %d end %d -> crossings %d, settled %s" % [step["rope"], step["end"], level.world.crossings.size(), level.world.is_settled()])
	_steps(240)
	var replayed: bool = level.is_solved()
	level.queue_free()
	level = used
	level.apply_level_data(loaded)
	_steps(30)
	if not replayed:
		return "solves here but its stored solution does not replay from a fresh load"
	return "solves" if passes == 1 else "solves (in %d passes)" % passes


func _trace(what: String, names: PackedStringArray) -> void:
	if not _args.has("verbose"):
		return
	var parts: PackedStringArray = PackedStringArray()
	for c in level.world.crossings:
		parts.append("%s>%s@%s" % [names[level.world.ropes.find(c.top)], names[level.world.ropes.find(c.bottom())], c.point.round()])
	print("    after %s: %s" % [what, ", ".join(parts)])


func _steps(n: int) -> void:
	for _i in n:
		level.step_world(DT)


func _settle() -> void:
	# Same order as the smoke test's replay (check, then step): one frame's difference can
	# change how a swinging rope ends up, so the two must agree.
	for _i in 600:
		if level.world.is_settled():
			return
		level.step_world(DT)


func _drag(pin: Pin, waypoints: PackedVector2Array, snap: bool) -> void:
	var world: RopeWorld = level.world
	world.grab(pin)
	for target in waypoints:
		var start: Vector2 = pin.drag_target
		for k in FRAMES_PER_WAYPOINT:
			pin.on_drag(start.lerp(target, float(k + 1) / FRAMES_PER_WAYPOINT))
			level.step_world(DT)
	_steps(20)
	if snap:
		level._held_touch = 0
		level._drop_held()
	else:
		world.release()
	_steps(30)
