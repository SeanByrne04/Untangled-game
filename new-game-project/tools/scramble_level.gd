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
## How far (px) every end is pulled in off its slot before the scramble.
const NUDGE: float = 80.0

## Each recipe: colours (left to right, the same for the top and bottom rows; rope k runs
## from top slot k to bottom slot k), star times, difficulty, scramble moves and the wanted
## number of starting crossings [min, max].
const RECIPES: Dictionary = {
	2: {"colors": ["red", "blue", "green"], "star_times": [60, 120], "difficulty": 2, "moves": 2, "crossings": [3, 4]},
	3: {"colors": ["blue", "green", "red"], "star_times": [75, 150], "difficulty": 3, "moves": 5, "crossings": [4, 5]},
	4: {"colors": ["red", "blue", "green", "yellow"], "star_times": [90, 180], "difficulty": 4, "moves": 4, "crossings": [5, 6]},
	5: {"colors": ["yellow", "red", "blue", "green"], "star_times": [120, 240], "difficulty": 5, "moves": 6, "crossings": [6, 8]},
}

var level: Level
var _args: Dictionary = {}


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		var kv: PackedStringArray = arg.trim_prefix("--").split("=", true, 1)
		_args[kv[0]] = kv[1] if kv.size() > 1 else "true"
	level = (load("res://scenes/main.tscn") as PackedScene).instantiate() as Level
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
	elif _frame == 4:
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
	var names: PackedStringArray = PackedStringArray(recipe["colors"])
	var colors: Array[Color] = []
	for name in names:
		colors.append(LevelData.COLORS[name])
	level.build_slots(colors, colors)
	var xs: Array[float] = Level.slot_xs(names.size())

	# Untangled board: each rope a smooth S down its own column, ends NUDGE in from its slots
	# (so no pin starts on a slot), wide enough to use up the rope's length.
	var specs: Array[Dictionary] = []
	for k in names.size():
		var length: float = Level.top_to_bottom_length(colors[k], colors, colors)
		specs.append({"color": colors[k], "path": _s_curve(xs[k], length), "length": length, "height": 1.0})
	level.build_from_specs(specs)
	_steps(60)
	var world: RopeWorld = level.world

	# Random moves: a different rope end each time, dragged sideways across 1-2 columns.
	var ends: Array[Vector2i] = []
	for k in names.size():
		ends.append(Vector2i(k, 0))
		ends.append(Vector2i(k, 1))
	var solution: Array[Dictionary] = []
	var moved: Dictionary = {}
	for m in int(recipe["moves"]):
		var pick: Vector2i = ends[rng.randi_range(0, ends.size() - 1)]
		ends.erase(pick)
		var rope: Rope = world.ropes[pick.x]
		var pin: Pin = rope.pin_start if pick.y == 0 else rope.pin_end
		var from: Vector2 = pin.position
		var dir: float = 1.0 if from.x < 360.0 else -1.0
		if rng.randf() < 0.25:
			dir = -dir
		var reach: float = rng.randf_range(240.0, 440.0)
		var to_middle: float = 1.0 if pick.y == 0 else -1.0
		var target: Vector2 = Vector2(
			clampf(from.x + dir * reach, 80.0, 640.0),
			clampf(from.y + to_middle * rng.randf_range(60.0, 320.0), 260.0, 950.0))
		var mid: Vector2 = from.lerp(target, 0.5) + Vector2(0.0, rng.randf_range(-60.0, 60.0))
		var waypoints: PackedVector2Array = PackedVector2Array([mid, target])
		_drag(pin, waypoints, false)
		_steps(60)
		_trace("scramble rope %d end %d" % [pick.x, pick.y], names)
		moved[pick] = true
		solution.push_front({"rope": pick.x, "end": pick.y, "path": PackedVector2Array([mid, _slot_point(xs, pick)])})
	_settle()
	# Ends the scramble never moved go straight back into their slots at the end.
	for k in names.size():
		for end in 2:
			if not moved.has(Vector2i(k, end)):
				solution.append({"rope": k, "end": end, "path": PackedVector2Array([_slot_point(xs, Vector2i(k, end))])})

	var data: LevelData = LevelData.new()
	data.id = "level_%03d" % number
	data.seed = seed
	data.hand_edited = true
	data.generator = "scramble_level.gd"
	data.difficulty = recipe["difficulty"]
	data.star_times = [float(recipe["star_times"][0]), float(recipe["star_times"][1])]
	data.top_slots = names
	data.bottom_slots = names
	for k in world.ropes.size():
		var rope: Rope = world.ropes[k]
		var p: PackedVector2Array = PackedVector2Array()
		for i in range(0, rope.point_count(), 2):
			p.append(rope.points[i])
		if (rope.point_count() - 1) % 2 != 0:
			p.append(rope.points[rope.point_count() - 1])
		data.ropes.append({"color": names[k], "path": p, "length": -1.0, "pins": PackedStringArray(["standard", "standard"])})
	for c in world.crossings:
		data.crossings.append({"over": world.ropes.find(c.top), "under": world.ropes.find(c.bottom()), "at": c.point})
	data.solution = solution
	return data


## A 1.5-wave S from NUDGE below the top slot row to NUDGE above the bottom row at column
## `x`, with its sideways swing chosen so the curve is `length` long.
func _s_curve(x: float, length: float) -> PackedVector2Array:
	var lo: float = 0.0
	var hi: float = 200.0
	var path: PackedVector2Array = PackedVector2Array()
	for _i in 30:
		var amp: float = (lo + hi) * 0.5
		path = PackedVector2Array()
		for s in 41:
			var t: float = s / 40.0
			path.append(Vector2(x + amp * sin(TAU * 0.75 * t), lerpf(Level.TOP_SLOT_Y + NUDGE, Level.BOTTOM_SLOT_Y - NUDGE, t)))
		var total: float = 0.0
		for i in range(1, path.size()):
			total += path[i - 1].distance_to(path[i])
		if total < length:
			lo = amp
		else:
			hi = amp
	return path


func _slot_point(xs: Array[float], end: Vector2i) -> Vector2:
	return Vector2(xs[end.x], Level.TOP_SLOT_Y if end.y == 0 else Level.BOTTOM_SLOT_Y)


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
	var names: PackedStringArray = loaded.top_slots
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
