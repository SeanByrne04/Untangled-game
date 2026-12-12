extends SceneTree
## Headless smoke test for the rope prototype. Drives pins by script and checks
## crossing persistence, the held-pin lift, taps, fixed length and the win check.
## Run: godot --headless --path new-game-project -s res://tests/smoke_test.gd

const DT: float = 1.0 / 60.0
const RED: Color = Level.RED
const BLUE: Color = Level.BLUE

var level: Level
var failures: int = 0
var _ran: bool = false


func _initialize() -> void:
	level = (load("res://scenes/main.tscn") as PackedScene).instantiate() as Level
	root.add_child(level)


func _process(_delta: float) -> bool:
	if _ran:
		return true
	_ran = true
	level.set_physics_process(false)
	_run()
	print("SMOKE TEST: %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(1 if failures > 0 else 0)
	return true


func _run() -> void:
	_test_level_format()
	_test_level_files()
	_test_default_level()
	_test_taps()
	_test_taut()
	_test_slide_under()
	_test_pull_out_from_under()
	_test_drag_over_makes_top()
	_test_pull_back_over_releases()
	_test_no_sideways_escape()
	_test_win()
	_test_pins_block_ropes()
	_test_fast_drags_no_passthrough()
	_test_smooth()
	_test_slot_touch_locks()
	_test_self_solid()
	_test_pin_drawn_under()
	_test_hook_bend_shows()


# --- Helpers ---------------------------------------------------------------

func _test_level_format() -> void:
	print("Level file format")
	var good: Dictionary = {
		"version": 2, "id": "t", "seed": 7, "hand_edited": true, "generator": "hand", "difficulty": 2,
		"star_times": [40, 90],
		"slots": [{"color": "red", "at": [200, 200]}, {"color": "blue", "at": [500, 200]}, {"color": "blue", "at": [200, 1000]}, {"color": "red", "at": [500, 1000]}],
		"ropes": [
			{"color": "red", "length": "auto", "pins": ["standard", "standard"], "path": [[200, 400], [500, 700]]},
			{"color": "blue", "length": 800, "path": [[500, 400], [200, 700]]},
		],
		"crossings": [{"over": 1, "under": 0, "at": [350, 550]}],
	}
	var data: LevelData = LevelData.from_dict(good)
	_check(data.is_valid(), "a well-formed level parses (%s)" % ", ".join(data.errors))
	_check(data.ropes.size() == 2 and data.ropes[0]["length"] < 0.0 and data.ropes[1]["length"] == 800.0, "rope lengths: auto and fixed")
	_check(absf(data.auto_length("red", 1.05) - Vector2(200, 200).distance_to(Vector2(500, 1000)) * 1.05) < 0.01,
		"auto length: its colour's two furthest slots, plus slack")
	_check(data.star_times == [40.0, 90.0] and data.seed == 7 and data.hand_edited, "star times, seed and hand_edited read")
	var again: LevelData = LevelData.from_dict(JSON.parse_string(JSON.stringify(data.to_dict())))
	_check(again.is_valid() and JSON.stringify(again.to_dict()) == JSON.stringify(data.to_dict()), "a level survives a save/load round trip")
	var bad: Dictionary = good.duplicate(true)
	bad["star_times"] = [90, 40]
	bad["ropes"][0]["color"] = "pink"
	bad["slots"] = [{"color": "red", "at": [200, 200]}, {"color": "red", "at": [230, 210]}, {"color": "blue", "at": [900, 200]}]
	bad["crossings"] = [{"over": 0, "under": 0, "at": [0, 0]}]
	_check(LevelData.from_dict(bad).errors.size() >= 6, "bad star times, colours, overlapping, off-board and missing slots, crossings are reported (%s)" % ", ".join(LevelData.from_dict(bad).errors))


func _test_level_files() -> void:
	print("Level files")
	var paths: PackedStringArray = Level.level_paths()
	_check(paths.size() >= 1 and paths[0].ends_with("level_001.json"), "levels found, level_001 first (%d)" % paths.size())
	for k in paths.size():
		var data: LevelData = LevelData.from_file(paths[k])
		_check(data.is_valid(), "%s is valid %s" % [paths[k].get_file(), ", ".join(data.errors)])
		if not data.is_valid():
			continue
		_check(level.load_level(k), "%s loads" % paths[k].get_file())
		_steps(30)
		_check(level.world.crossings.size() >= data.crossings.size(), "%s starts tangled (%d crossings)" % [paths[k].get_file(), level.world.crossings.size()])
		for c in data.crossings:
			var found: bool = false
			for x in level.world.crossings:
				if x.top == level.world.ropes[c["over"]] and x.bottom() == level.world.ropes[c["under"]] and x.point.distance_to(c["at"]) < 120.0:
					found = true
			_check(found, "%s: rope %d over rope %d near %s" % [paths[k].get_file(), c["over"], c["under"], c["at"]])
		_check(not level.is_solved(), "%s isn't already solved" % paths[k].get_file())
	# Each level's stored solution, replayed: proves every level is solvable.
	for k in paths.size():
		var data: LevelData = LevelData.from_file(paths[k])
		if data.solution.is_empty():
			_check(false, "%s has a solution to replay" % paths[k].get_file())
			continue
		level.load_level(k)
		_steps(30)
		for step in data.solution:
			var rope: Rope = level.world.ropes[step["rope"]]
			var waypoints: Array[Vector2] = []
			for p: Vector2 in step["path"]:
				waypoints.append(p)
			_drag(rope.pin_start if step["end"] == 0 else rope.pin_end, waypoints)
			for _i in 120:
				if level.world.is_settled():
					break
				level.world.step(DT)
		_steps(240)
		var loose: PackedStringArray = PackedStringArray()
		for pin in level.world.pins:
			if not pin.is_in_matching_slot():
				loose.append("%s pin at %s" % [_color_name(pin.color), pin.position.round()])
		_check(level.is_solved(), "%s: its solution solves it (crossings left %d; %s)" % [paths[k].get_file(), level.world.crossings.size(), ", ".join(loose)])
	level.load_level(0)
	var tops: String = _crossing_top_names()
	level.build_level()
	_check(_crossing_top_names() == tops, "Reset restores the file's over/under (%s)" % tops)


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok   ", msg)
	else:
		failures += 1
		print("  FAIL ", msg)


func _steps(n: int) -> void:
	for _i in n:
		level.world.step(DT)


func _load(specs: Array[Dictionary]) -> void:
	level.build_from_specs(specs)
	level.set_physics_process(false)
	_steps(30)


func _pin_near(pos: Vector2) -> Pin:
	var best: Pin = null
	for pin in level.world.pins:
		if best == null or pin.position.distance_to(pos) < best.position.distance_to(pos):
			best = pin
	return best


func _max_stretch() -> float:
	var s: float = 0.0
	for rope in level.world.ropes:
		s = maxf(s, rope.stretch_ratio())
	return s


## Grab a pin, drag it through `waypoints` (~0.5 s per leg), release with slot snap.
## Returns the worst rope stretch seen.
func _drag(pin: Pin, waypoints: Array[Vector2]) -> float:
	var world: RopeWorld = level.world
	world.grab(pin)
	var worst: float = 0.0
	for target in waypoints:
		var start: Vector2 = pin.drag_target
		for k in 30:
			pin.on_drag(start.lerp(target, float(k + 1) / 30.0))
			world.step(DT)
			worst = maxf(worst, _max_stretch())
	_steps(20)
	level._held_touch = 0
	level._drop_held()
	_steps(30)
	return worst


func _crossing_top_names() -> String:
	var names: PackedStringArray = PackedStringArray()
	for c in level.world.crossings:
		names.append(_color_name(c.top.color))
	return ",".join(names)


func _color_name(color: Color) -> String:
	for name in LevelData.COLORS:
		if LevelData.COLORS[name] == color:
			return name
	return color.to_html()


func _single_crossing_specs() -> Array[Dictionary]:
	return [
		{"color": RED, "path": PackedVector2Array([Vector2(100, 600), Vector2(620, 600)]), "height": 2.0},
		{"color": BLUE, "path": PackedVector2Array([Vector2(360, 300), Vector2(360, 900)]), "height": 1.0},
	]


# --- Tests -----------------------------------------------------------------

func _test_default_level() -> void:
	print("Default level")
	level.load_level(0)
	level.set_physics_process(false)
	var world: RopeWorld = level.world
	var red: Rope = world.ropes[0]
	var blue: Rope = world.ropes[1]
	var green: Rope = world.ropes[2]
	_check(world.crossings.size() == 3, "three crossings at start (got %d)" % world.crossings.size())
	for c in world.crossings:
		var expect: Rope = green if (c.rope_a == green or c.rope_b == green) else (red if c.point.y < 600.0 else blue)
		_check(c.top == expect, "crossing at y=%.0f has %s on top" % [c.point.y, ["red", "blue", "green"][world.ropes.find(expect)]])
	_steps(180)
	_check(world.crossings.size() == 3, "crossings persist while idle (got %d)" % world.crossings.size())
	_check(_max_stretch() < 1.03, "ropes keep length while idle (max stretch %.3f)" % _max_stretch())
	_check(world.is_settled(), "board settles (max v %.3f)" % world.max_point_speed())
	_check(not level.is_solved(), "not solved at start")
	for k in world.ropes.size():
		var want: float = level.data.ropes[k]["length"]
		_check(absf(world.ropes[k].rest_length - want) < 12.0, "rope %d is the file's length (%.0f, want ~%.0f)" % [k, world.ropes[k].rest_length, want])

	var tops_before: String = _crossing_top_names()
	var heights_before: Array[float] = [red.base_height, blue.base_height]
	world.grab(_pin_near(Vector2(290, 330)))
	_check(_crossing_top_names() == tops_before, "grabbing a pin flips no crossing")
	_check(red.base_height == heights_before[0] and blue.base_height == heights_before[1], "grabbing does not change rope draw order")
	var lifted: int = 0
	for i in blue.point_count():
		if blue.is_lifted(i):
			lifted += 1
	_check(lifted <= RopeWorld.LIFT_POINTS, "only the held pin's end is lifted (%d points)" % lifted)
	world.release()


func _test_taps() -> void:
	print("Taps do nothing")
	level.load_level(0)
	level.set_physics_process(false)
	var world: RopeWorld = level.world
	_steps(30)
	var pin: Pin = world.pins[0]
	var before: String = _snapshot()
	var pos_before: Vector2 = pin.position
	_touch(pin.position, true)
	_check(world.held_pin == null, "touch down alone does not grab")
	_steps(5)
	_touch(pin.position, false)
	_steps(5)
	level.tick_timer(DT)
	_check(_snapshot() == before, "tap changes no heights, crossings, draw order or timer")
	_check(pin.position == pos_before, "tap does not move the pin")

	_touch(pin.position, true)
	_touch_drag(pin.position + Vector2(6, 0))
	_check(world.held_pin == null, "6 px wiggle stays under the drag threshold")
	_touch(pin.position + Vector2(6, 0), false)
	_check(_snapshot() == before, "sub-threshold wiggle counts as a tap")

	_touch(pin.position, true)
	_touch_drag(pin.position + Vector2(25, 0))
	_check(world.held_pin == pin, "dragging past the threshold grabs the pin")
	_steps(10)
	level.tick_timer(DT)
	_touch(pin.position, false)
	_check(level.timer_started and level.elapsed > 0.0, "a real drag starts the timer")


func _test_taut() -> void:
	print("Fixed length")
	level.load_level(0)
	level.set_physics_process(false)
	var world: RopeWorld = level.world
	var red: Rope = world.ropes[0]
	var pin: Pin = _pin_near(Vector2(170, 470))
	world.grab(pin)
	var worst: float = 0.0
	for _k in 90:
		pin.on_drag(Vector2(700, 100))
		world.step(DT)
		worst = maxf(worst, red.stretch_ratio())
	world.release()
	_check(worst < RopeWorld.MAX_STRETCH + 0.03, "pulling past reach does not stretch the rope (worst %.3f)" % worst)
	# Red's end swings back over blue where red already lies on top, which may release that
	# crossing. Blue's crossing over red's other end must be untouched (never flipped).
	var blue_tops: int = 0
	for c in world.crossings:
		if c.top == world.ropes[1]:
			blue_tops += 1
	_check(blue_tops == 1 and world.crossings.size() <= 2, "taut pull flips nothing; blue's crossing stays (%s)" % _crossing_top_names())


func _test_slide_under() -> void:
	print("Crossings slide and persist")
	_load(_single_crossing_specs())
	var world: RopeWorld = level.world
	_check(world.crossings.size() == 1 and _crossing_top_names() == "red", "one crossing, red on top")
	var worst: float = _drag(_pin_near(Vector2(360, 900)), [Vector2(600, 950)] as Array[Vector2])
	_check(world.crossings.size() == 1 and _crossing_top_names() == "red", "dragging blue's bottom end sideways keeps red on top (%s)" % _crossing_top_names())
	worst = maxf(worst, _drag(_pin_near(Vector2(360, 300)), [Vector2(150, 320)] as Array[Vector2]))
	_check(world.crossings.size() == 1 and _crossing_top_names() == "red", "dragging blue's top end sideways keeps red on top (%s)" % _crossing_top_names())
	_check(worst < RopeWorld.MAX_STRETCH + 0.03, "no stretching (worst %.3f)" % worst)


func _test_pull_out_from_under() -> void:
	print("Pulling an end out from under")
	_load(_single_crossing_specs())
	var world: RopeWorld = level.world
	_drag(_pin_near(Vector2(360, 900)), [Vector2(360, 450)] as Array[Vector2])
	_check(world.crossings.is_empty(), "blue's end threaded back under red removes the crossing (left %d: %s)" % [world.crossings.size(), _crossing_top_names()])
	_drag(_pin_near(Vector2(360, 450)), [Vector2(640, 250)] as Array[Vector2])
	_steps(60)
	_check(world.crossings.is_empty() and world.under_passes.is_empty(), "slack loop slides out from under red (crossings %d, under-passes %d)" % [world.crossings.size(), world.under_passes.size()])


func _test_drag_over_makes_top() -> void:
	print("Dragging over makes the dragged rope top")
	_load(_single_crossing_specs())
	var world: RopeWorld = level.world
	_drag(_pin_near(Vector2(360, 900)), [Vector2(360, 450)] as Array[Vector2])
	_drag(_pin_near(Vector2(360, 450)), [Vector2(560, 250)] as Array[Vector2])
	_drag(_pin_near(Vector2(560, 250)), [Vector2(560, 850)] as Array[Vector2])
	_check(world.crossings.size() == 1 and _crossing_top_names() == "blue", "dragging blue's end back across red puts blue on top (%s)" % _crossing_top_names())


func _test_pull_back_over_releases() -> void:
	print("Pulling an end back over a rope it lies on releases it")
	_load([
		{"color": RED, "path": PackedVector2Array([Vector2(100, 600), Vector2(460, 600)]), "height": 2.0},
		{"color": BLUE, "path": PackedVector2Array([Vector2(360, 300), Vector2(360, 900)]), "height": 1.0},
	])
	var world: RopeWorld = level.world
	_check(world.crossings.size() == 1 and _crossing_top_names() == "red", "red starts on top of blue")
	# Red's short tail past blue: swing its end back over blue to the left.
	_drag(_pin_near(Vector2(460, 600)), [Vector2(250, 470)] as Array[Vector2])
	_steps(60)
	_check(world.crossings.is_empty(), "red's end passes back over blue and the crossing is released (left %d: %s)" % [world.crossings.size(), _crossing_top_names()])
	_check(world.under_passes.is_empty(), "red's slack has slid off blue")


func _test_no_sideways_escape() -> void:
	print("Trapped ropes can't escape sideways")
	# Red U lies over a straight blue rope twice. Lifting red's ends must not peel it off:
	# crossings only go away over a rope end.
	_load([
		{"color": RED, "path": PackedVector2Array([Vector2(250, 480), Vector2(250, 720), Vector2(470, 720), Vector2(470, 480)]), "height": 2.0},
		{"color": BLUE, "path": PackedVector2Array([Vector2(60, 600), Vector2(660, 600)]), "height": 1.0},
	])
	var world: RopeWorld = level.world
	_check(world.crossings.size() == 2, "two crossings, red on top of both (%s)" % _crossing_top_names())
	_drag(_pin_near(Vector2(250, 480)), [Vector2(250, 200)] as Array[Vector2])
	_drag(_pin_near(Vector2(470, 480)), [Vector2(470, 200)] as Array[Vector2])
	_steps(60)
	_check(world.crossings.size() == 2, "both crossings survive pulling red's ends up (%d)" % world.crossings.size())


func _test_win() -> void:
	print("Win check")
	_load([
		{"color": RED, "path": PackedVector2Array([Vector2(150, 600), Vector2(360, 680), Vector2(570, 600)]), "height": 2.0},
		{"color": BLUE, "path": PackedVector2Array([Vector2(360, 400), Vector2(360, 850)]), "height": 1.0},
	])
	var world: RopeWorld = level.world
	_check(world.crossings.size() == 1, "starts with one crossing")
	# Pull blue's top end out from under red, then put every pin in its slot.
	_drag(_pin_near(Vector2(360, 400)), [Vector2(360, 900)] as Array[Vector2])
	_check(world.crossings.is_empty(), "blue freed (left %d)" % world.crossings.size())
	_drag(_pin_near(Vector2(360, 900)), [Vector2(135, 1060)] as Array[Vector2])
	_drag(_pin_near(Vector2(360, 850)), [Vector2(285, 1060)] as Array[Vector2])
	# Red is only 450 long: walk it up one end at a time so each move is in reach.
	_drag(_pin_near(Vector2(570, 600)), [Vector2(585, 300)] as Array[Vector2])
	_drag(_pin_near(Vector2(150, 600)), [Vector2(285, 160)] as Array[Vector2])
	# Last pin: dropped short of the slot so it glides in. No win until the board settles.
	var last: Pin = _pin_near(Vector2(585, 300))
	world.grab(last)
	for k in 30:
		last.on_drag(Vector2(585, 300).lerp(Vector2(585, 200), float(k + 1) / 30.0))
		world.step(DT)
	level._held_touch = 0
	level._drop_held()
	_check(world.gliding_pin == last and not level.is_solved(), "no win while the last pin is still gliding into its slot")
	_steps(240)
	var in_slots: int = 0
	for pin in world.pins:
		if pin.is_in_matching_slot():
			in_slots += 1
	_check(in_slots == 4, "all four pins in matching slots (got %d)" % in_slots)
	_check(world.crossings.is_empty(), "no crossings (got %d)" % world.crossings.size())
	_check(level.is_solved(), "level reports solved")
	level.elapsed = 75.0
	level.timer_started = true
	level._physics_process(DT)
	_check(level.won and absf(level.elapsed - 75.0) < 0.001, "the timer stops on the win (%.2f s)" % level.elapsed)
	var times: Array[float] = [60.0, 120.0]
	_check(Level.stars_for(30.0, times) == 3 and Level.stars_for(75.0, times) == 2 and Level.stars_for(600.0, times) == 1,
		"stars from time: 3 fast, 2 medium, at least 1 always")
	_check(level._complete.visible, "the level-complete screen shows")
	level.replay()
	_check(not level._complete.visible and level.elapsed == 0.0 and not level.timer_started and world.crossings.size() == 1,
		"Replay restores this layout, zeroes the timer and hides the screen")
	level.load_level(0)
	level.won = true
	level._update_hud()
	level.next_level()
	var expect: int = 1 if Level.level_count() > 1 else 0
	_check(level.level_index == expect and not level.won and not level._complete.visible, "Next loads the next level (%d)" % level.level_index)
	level.load_level(Level.level_count() - 1)
	level.next_level()
	_check(level.level_index == 0, "Next after the last level goes back to level 1")


func _test_pins_block_ropes() -> void:
	print("Ropes can't pass over a resting pin")
	_load([
		{"color": RED, "path": PackedVector2Array([Vector2(150, 560), Vector2(570, 560)]), "height": 1.0},
		{"color": BLUE, "path": PackedVector2Array([Vector2(360, 300), Vector2(360, 470)]), "height": 2.0},
	])
	var world: RopeWorld = level.world
	var blue_pin: Pin = world.ropes[1].pin_end
	# Swing red's left end up past blue's lower pin: red's body sweeps into the pin.
	_drag(_pin_near(Vector2(150, 560)), [Vector2(150, 250)] as Array[Vector2])
	var closest: float = INF
	var red: Rope = world.ropes[0]
	for i in red.segment_count():
		closest = minf(closest, Geometry2D.get_closest_point_to_segment(blue_pin.position, red.points[i], red.points[i + 1]).distance_to(blue_pin.position))
	_check(closest >= Pin.RADIUS + red.thickness * 0.5 - 1.5, "red is held off blue's pin (closest %.1f px)" % closest)
	_check(world.crossings.is_empty(), "red caught on the pin, not over it (crossings %d)" % world.crossings.size())


func _test_fast_drags_no_passthrough() -> void:
	print("Fast drags never push a rope through another")
	level.load_level(0)
	level.set_physics_process(false)
	var world: RopeWorld = level.world
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 7
	for m in 15:
		var pin: Pin = world.pins[rng.randi() % world.pins.size()]
		world.grab(pin)
		pin.on_drag(Vector2(rng.randf_range(60, 660), rng.randf_range(150, 1100)))
		_steps(20)
		pin.on_drag(Vector2(rng.randf_range(60, 660), rng.randf_range(150, 1100)))
		_steps(10)
		world.release()
		_steps(10)
	_steps(120)
	var bad: int = 0
	var ra: Rope = world.ropes[0]
	var rb: Rope = world.ropes[1]
	for i in ra.segment_count():
		for j in rb.segment_count():
			if Geometry2D.segment_intersects_segment(ra.points[i], ra.points[i + 1], rb.points[j], rb.points[j + 1]) == null:
				continue
			var known: bool = false
			for c in world.crossings:
				if absi(c.seg_a - i) <= 8 and absi(c.seg_b - j) <= 8:
					known = true
			if not known:
				bad += 1
	_check(bad == 0, "every overlap at rest is a real crossing (%d unexplained)" % bad)
	_check(world.under_passes.is_empty(), "nothing left half-threaded at rest")
	_check(world.is_settled(), "board settles")


func _max_bend_degrees() -> float:
	var worst: float = 0.0
	for rope in level.world.ropes:
		for i in range(1, rope.point_count() - 1):
			var d1: Vector2 = rope.points[i] - rope.points[i - 1]
			var d2: Vector2 = rope.points[i + 1] - rope.points[i]
			if d1.length_squared() > 0.01 and d2.length_squared() > 0.01:
				worst = maxf(worst, rad_to_deg(absf(d1.angle_to(d2))))
	return worst


func _test_smooth() -> void:
	print("Smoothness")
	level.load_level(0)
	level.set_physics_process(false)
	var world: RopeWorld = level.world
	_steps(60)
	var pin: Pin = _pin_near(Vector2(330, 990))
	world.grab(pin)
	var worst: float = 0.0
	# Fast flick: the finger jumps 300 px in 3 frames, then whips back.
	var targets: Array[Vector2] = [Vector2(620, 1000), Vector2(620, 1000), Vector2(620, 1000), Vector2(150, 950), Vector2(150, 950), Vector2(150, 950)]
	for target in targets:
		pin.on_drag(target)
		for _k in 10:
			world.step(DT)
			worst = maxf(worst, _max_bend_degrees())
	world.release()
	_check(worst < 60.0, "fast drags never fold a joint past 60 degrees (worst %.0f)" % worst)
	_steps(240)
	_check(world.is_settled(), "board settles after the flick")
	var before: PackedVector2Array = world.ropes[0].points
	_steps(60)
	var wobble: float = 0.0
	for i in before.size():
		wobble = maxf(wobble, before[i].distance_to(world.ropes[0].points[i]))
	_check(wobble < 0.5, "a rope at rest doesn't wobble (moved %.2f px in 1 s)" % wobble)
	_check(world.asleep, "simulation sleeps when settled")


# --- Input helpers ---------------------------------------------------------

func _touch(pos: Vector2, pressed: bool) -> void:
	var ev: InputEventScreenTouch = InputEventScreenTouch.new()
	ev.index = 0
	ev.position = pos
	ev.pressed = pressed
	level._unhandled_input(ev)


func _touch_drag(pos: Vector2) -> void:
	var ev: InputEventScreenDrag = InputEventScreenDrag.new()
	ev.index = 0
	ev.position = pos
	level._unhandled_input(ev)


func _snapshot() -> String:
	var parts: PackedStringArray = PackedStringArray()
	for rope in level.world.ropes:
		parts.append("%s|%s" % [rope.base_height, rope.heights])
	for c in level.world.crossings:
		parts.append("%d:%d:%d" % [c.seg_a, c.seg_b, level.world.ropes.find(c.top)])
	parts.append("%s %.3f" % [level.timer_started, level.elapsed])
	return ";".join(parts)


func _test_slot_touch_locks() -> void:
	print("Slots lock a touching pin")
	_load([{"color": RED, "path": PackedVector2Array([Vector2(400, 330), Vector2(670, 330)]), "height": 1.0}])
	var world: RopeWorld = level.world
	var slot: Slot = null
	for sl in level.slots:
		if sl.is_top and sl.color == RED and sl.position.x > 300.0:
			slot = sl
	# Dropped with only its rim overlapping the slot's rim.
	var pin: Pin = _pin_near(Vector2(670, 330))
	_drag(pin, [slot.position + Vector2(40, 30)] as Array[Vector2])
	_check(pin.slot == slot, "pin touching the slot's edge locks into it")
	_steps(60)
	_check(pin.position.distance_to(slot.position) < 1.0, "locked pin moves to the slot centre (off by %.1f)" % pin.position.distance_to(slot.position))
	var other: Pin = _pin_near(Vector2(400, 330))
	var near: Slot = null
	for sl in level.slots:
		if sl.is_top and sl.color == RED and sl.position.x < 300.0:
			near = sl
	_drag(other, [near.position + Vector2(0, Slot.SNAP_RADIUS + 15.0)] as Array[Vector2])
	_check(other.slot == null, "a pin clear of every slot doesn't lock")


## Segments of one rope (SELF_GAP or more apart) that intersect.
func _self_intersections(rope: Rope) -> int:
	var n: int = 0
	for i in rope.segment_count():
		for j in range(i + RopeWorld.SELF_GAP, rope.segment_count()):
			if Geometry2D.segment_intersects_segment(rope.points[i], rope.points[i + 1], rope.points[j], rope.points[j + 1]) != null:
				n += 1
	return n


func _test_self_solid() -> void:
	print("A rope is solid to itself")
	_load([{"color": RED, "path": PackedVector2Array([Vector2(220, 500), Vector2(500, 500), Vector2(500, 580), Vector2(220, 580)]), "height": 1.0}])
	var rope: Rope = level.world.ropes[0]
	# Drag one end down across the rope's other leg, then around and back up.
	_drag(_pin_near(Vector2(220, 500)), [Vector2(300, 700), Vector2(450, 650), Vector2(380, 420)] as Array[Vector2])
	_steps(120)
	_check(_self_intersections(rope) == 0, "no part of the rope ends up through itself (%d)" % _self_intersections(rope))
	_check(level.world.is_settled(), "and it settles")


func _test_pin_drawn_under() -> void:
	print("A pin going under a rope is drawn under it")
	_load(_single_crossing_specs())
	var world: RopeWorld = level.world
	var pin: Pin = _pin_near(Vector2(360, 900))
	world.grab(pin)
	for k in 40:
		pin.on_drag(Vector2(360, 900).lerp(Vector2(360, 594), minf(1.0, (k + 1) / 30.0)))
		world.step(DT)
	var seg: PackedInt32Array = PackedInt32Array()
	_check(world.pin_cover(pin, seg) == world.ropes[0], "blue's end threaded under red reports red covering it")
	_check(pin.z_index < RopeRenderer.Z_PATCH + 100 and pin.z_index == RopeRenderer.Z_COVERED_PIN, "pin drawn under red (z %d)" % pin.z_index)
	for k in 30:
		pin.on_drag(Vector2(360, 594).lerp(Vector2(360, 420), minf(1.0, (k + 1) / 20.0)))
		world.step(DT)
	_check(pin.z_index == RopeRenderer.Z_TOP, "clear of red, the pin is back on top (z %d)" % pin.z_index)
	world.release()


func _test_hook_bend_shows() -> void:
	print("A rope hooked around another shows its bend beyond it")
	_load([
		{"color": RED, "path": PackedVector2Array([Vector2(120, 600), Vector2(600, 600)]), "height": 1.0},
		{"color": BLUE, "path": PackedVector2Array([Vector2(260, 380), Vector2(320, 680), Vector2(400, 680), Vector2(460, 380)]),
			"height": 0.0, "height_from": 0.5, "height_after": 2.0},
	])
	var world: RopeWorld = level.world
	var red: Rope = world.ropes[0]
	var blue: Rope = world.ropes[1]
	# Pull both ends up so the U tightens against red.
	_drag(blue.pin_start, [Vector2(300, 300)] as Array[Vector2])
	_drag(blue.pin_end, [Vector2(420, 300)] as Array[Vector2])
	_steps(120)
	var tops: Array[Rope] = []
	for c in world.crossings:
		tops.append(c.top)
	_check(world.crossings.size() == 2 and tops.has(red) and tops.has(blue), "blue still hooks red: under once, over once")
	# The bottom of the U must sit clear of red, not folded up underneath it.
	var apex: Vector2 = blue.points[0]
	for p in blue.points:
		if p.y > apex.y:
			apex = p
	var gap: float = INF
	for i in red.segment_count():
		gap = minf(gap, Geometry2D.get_closest_point_to_segment(apex, red.points[i], red.points[i + 1]).distance_to(apex))
	# Touching would be (red + blue) / 2 = 20 px; folded under red it was 23. The U must clear
	# red with a visible hole inside the bend.
	var clear: float = (red.thickness + blue.thickness) * 0.5 + 6.0
	_check(gap >= clear, "the U's bend lies beyond red (%.0f px from red's centre, need %.0f)" % [gap, clear])

