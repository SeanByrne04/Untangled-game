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

## Each recipe: ropes, each with its solved route [[x, y], ...] - the first and last points
## are its two slots, and the points between let it bend (round the board edge, say). The
## rope's length is the route's length times Level.ROPE_SLACK, "pins" optionally gives
## its two pin types (default standard) and "type" its rope type ("normal" or "elastic"). Also: star times,
## difficulty and the wanted number of starting crossings [min, max]. Every pin end is
## dragged once in the scramble, in random order, across another rope.
const RECIPES: Dictionary = {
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
	5: {"star_times": [150, 300], "difficulty": 5, "crossings": [9, 13], "ropes": [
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
	level = (load("res://scenes/level.tscn") as PackedScene).instantiate() as Level
	root.add_child(level)


var _frame: int = 0
var _ok: bool = false


func _process(_delta: float) -> bool:
	_frame += 1
	if _frame == 1:
		level.set_physics_process(false)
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
		if result == "solves":
			print("level %d: %d ropes, %d crossings, seed %d -> %s" % [number, data.ropes.size(), n, seed, path])
			return true
	push_error("no seed in %d..%d worked for level %d" % [first, first + tries - 1, number])
	return false


## Builds the solved board, scrambles it with `seed`, and returns the tangled level.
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
		var length: float = _path_length(route) * Level.ROPE_SLACK
		lengths.append(length)
		var pins: PackedStringArray = PackedStringArray(ropes[k].get("pins", ["standard", "standard"]))
		specs.append({"color": color, "path": _with_slack(route, length), "height": 1.0, "pins": pins,
			"elastic": ropes[k].get("type", "normal") == "elastic"})
		ends.append(Vector2i(k, 0))
		ends.append(Vector2i(k, 1))
	level.build_slots(slot_list)
	level.build_from_specs(specs)
	_steps(60)
	var world: RopeWorld = level.world

	# Every end dragged once, in random order: 150-350 px in a random direction.
	var solution: Array[Dictionary] = []
	var area: Rect2 = LevelData.SLOT_AREA
	while not ends.is_empty():
		var pick: Vector2i = ends[rng.randi_range(0, ends.size() - 1)]
		ends.erase(pick)
		var rope: Rope = world.ropes[pick.x]
		var pin: Pin = rope.pin_start if pick.y == 0 else rope.pin_end
		var from: Vector2 = pin.position
		# Across another rope, somewhere the rope can reach, at least 150 px away, clear of slots.
		var anchor: Vector2 = world.other_pin(pin).position
		var target: Vector2 = from
		for _try in 200:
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
			if not area.has_point(t) or t.distance_to(from) < 150.0 or t.distance_to(anchor) > rope.rest_length * 0.85:
				continue
			var on_slot: bool = false
			for sl in slot_list:
				if (sl["at"] as Vector2).distance_to(t) < Slot.SNAP_RADIUS + 20.0:
					on_slot = true
			if not on_slot:
				target = t
				break
		var mid: Vector2 = from.lerp(target, 0.5) + Vector2(rng.randf_range(-60.0, 60.0), rng.randf_range(-60.0, 60.0))
		_drag(pin, PackedVector2Array([mid, target]), false)
		_steps(60)

		_trace("scramble rope %d end %d" % [pick.x, pick.y], _names(ropes))
		var route: PackedVector2Array = _route(ropes[pick.x])
		var slot_at: Vector2 = route[0] if pick.y == 0 else route[route.size() - 1]
		solution.push_front({"rope": pick.x, "end": pick.y, "path": PackedVector2Array([mid, slot_at])})
	# A pin that stopped short on a slot (rope taut) is nudged off it, trying 8 directions.
	for pin in world.pins:
		for sl in slot_list:
			var at: Vector2 = sl["at"]
			if pin.position.distance_to(at) >= Slot.SNAP_RADIUS + 5.0:
				continue
			var base: float = (pin.position - at).angle() if pin.position != at else 0.0
			for d in 8:
				var dir: Vector2 = Vector2.from_angle(base + TAU * d / 8.0)
				_drag(pin, PackedVector2Array([(at + dir * (Slot.SNAP_RADIUS + 35.0)).clamp(area.position, area.end)]), false)
				if pin.position.distance_to(at) >= Slot.SNAP_RADIUS + 5.0:
					break
	_settle()

	var data: LevelData = LevelData.new()
	data.id = "level_%03d" % number
	data.seed = seed
	data.hand_edited = true
	data.generator = "scramble_level.gd"
	data.difficulty = recipe["difficulty"]
	data.star_times = [float(recipe["star_times"][0]), float(recipe["star_times"][1])]
	data.slots = slot_data
	for k in world.ropes.size():
		var rope: Rope = world.ropes[k]
		# Every point, so the level reloads with exactly the same crossings.
		data.ropes.append({"color": ropes[k]["color"], "path": rope.points.duplicate(), "length": rope.rest_length,
			"pins": PackedStringArray(ropes[k].get("pins", ["standard", "standard"])), "type": ropes[k].get("type", "normal")})
	for c in world.crossings:
		data.crossings.append({"over": world.ropes.find(c.top), "under": world.ropes.find(c.bottom()), "at": c.point})
	data.solution = solution
	return data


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


## `route` resampled, with a gentle sideways bulge (toward the board centre) so its length
## is `length`: the solved rope has its slack, and its ends stay on its slots.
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
	var lo: float = 0.0
	var hi: float = 300.0
	var out: PackedVector2Array = base
	for _i in 30:
		var amp: float = (lo + hi) * 0.5
		out = PackedVector2Array()
		for s in n + 1:
			out.append(base[s] + normals[s] * amp * sin(PI * float(s) / float(n)))
		if _path_length(out) < length:
			lo = amp
		else:
			hi = amp
	return out


## Reloads the saved file and replays its solution: "solves", or why not.
func _verify(number: int, path: String) -> String:
	var loaded: LevelData = LevelData.from_file(path)
	var world: RopeWorld = level.world
	level.level_index = number - 1
	level.apply_level_data(loaded)
	_steps(30)
	if world.crossings.size() != loaded.crossings.size():
		return "reloads with %d crossings, not %d" % [world.crossings.size(), loaded.crossings.size()]
	for pin in world.pins:
		for slot in level.slots:
			if pin.position.distance_to(slot.position) < Slot.SNAP_RADIUS:
				return "a pin starts on a slot"
	var names: PackedStringArray = PackedStringArray()
	for r in loaded.ropes:
		names.append(r["color"])
	for step in loaded.solution:
		var r: Rope = world.ropes[step["rope"]]
		_drag(r.pin_start if step["end"] == 0 else r.pin_end, step["path"], true)
		_settle()
		_trace("solve rope %d end %d" % [step["rope"], step["end"]], names)
	_settle()
	var solved: bool = level.is_solved()
	level.apply_level_data(loaded)
	_steps(30)
	return "solves" if solved else "solution leaves %d crossings" % world.crossings.size()


func _trace(what: String, names: PackedStringArray) -> void:
	if not _args.has("verbose"):
		return
	var parts: PackedStringArray = PackedStringArray()
	for c in level.world.crossings:
		parts.append("%s>%s@%s" % [names[level.world.ropes.find(c.top)], names[level.world.ropes.find(c.bottom())], c.point.round()])
	print("    after %s: %s" % [what, ", ".join(parts)])


func _steps(n: int) -> void:
	for _i in n:
		level.world.step(DT)


func _settle() -> void:
	for _i in 600:
		level.world.step(DT)
		if level.world.is_settled():
			return


func _drag(pin: Pin, waypoints: PackedVector2Array, snap: bool) -> void:
	var world: RopeWorld = level.world
	world.grab(pin)
	for target in waypoints:
		var start: Vector2 = pin.drag_target
		for k in FRAMES_PER_WAYPOINT:
			pin.on_drag(start.lerp(target, float(k + 1) / FRAMES_PER_WAYPOINT))
			world.step(DT)
	_steps(20)
	if snap:
		level._held_touch = 0
		level._drop_held()
	else:
		world.release()
	_steps(30)
