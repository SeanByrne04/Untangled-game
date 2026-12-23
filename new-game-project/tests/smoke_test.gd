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
	level = (load("res://scenes/level.tscn") as PackedScene).instantiate() as Level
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
	PlaytestLog.path = ""  # never write to the real playtest log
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
	_test_pull_back_leaves_nothing_caught()
	_test_win()
	_test_pins_block_ropes()
	_test_fast_drags_no_passthrough()
	_test_smooth()
	_test_slot_touch_locks()
	_test_self_solid()
	_test_pin_drawn_under()
	_test_hook_bend_shows()
	_test_lower_rope_stays_caught()
	_test_weight_pin()
	_test_weight_swings()
	_test_balloon_pin()
	_test_sticky_pin()
	_test_fast_drag_keeps_route()
	_test_elastic_rope()
	_test_dev_editor()
	_test_anchor()
	_test_fixed_end()
	_test_mirror_pin()
	_test_ghost_rope()
	_test_playtest_log()
	_test_progress()
	_test_game_shell()
	_test_cosmetics()
	_test_ads()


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
	# Each level's stored solution, replayed: proves the level is solvable. By default only
	# levels 1-5, every 10th and every milestone (each replay takes a while); pass
	# -- --all-levels to replay them all.
	var all: bool = OS.get_cmdline_user_args().has("--all-levels")
	var replayed: int = 0
	for k in paths.size():
		var number: int = k + 1
		if not all and number > 5 and number % 10 != 0 and number % 15 != 0:
			continue
		replayed += 1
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
			for _i in 600:
				if level.world.is_settled():
					break
				level.step_world(DT)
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


## Loads the hand-made level the tests below were written for (a fixture, so the ladder is free to change).
func _load_hand_level() -> void:
	level.apply_level_data(LevelData.from_file("res://tests/fixtures/hand_level.json"))


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok   ", msg)
	else:
		failures += 1
		print("  FAIL ", msg)


func _steps(n: int) -> void:
	for _i in n:
		level.step_world(DT)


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
			level.step_world(DT)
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
	_load_hand_level()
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
	_load_hand_level()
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
	_load_hand_level()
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
	print("Over only: dragging the lower rope back across wraps it round")
	_load(_single_crossing_specs())
	var world: RopeWorld = level.world
	_drag(_pin_near(Vector2(360, 900)), [Vector2(420, 450)] as Array[Vector2])
	var names: String = _crossing_top_names()
	_check(world.crossings.size() == 2 and names.contains("red") and names.contains("blue"),
		"blue's end passes over red: one wrap, red over once and blue over once (%s)" % names)
	for u in world.under_passes:
		_check(u.on_top, "nothing is ever threaded underneath")
	_drag(_pin_near(Vector2(420, 450)), [Vector2(360, 900)] as Array[Vector2])
	_steps(60)
	_check(world.crossings.size() == 1 and _crossing_top_names() == "red", "moving it back undoes the wrap (%s)" % _crossing_top_names())


func _test_drag_over_makes_top() -> void:
	print("Dragging over makes the dragged rope top")
	_load([
		{"color": RED, "path": PackedVector2Array([Vector2(100, 600), Vector2(620, 600)]), "height": 2.0},
		{"color": BLUE, "path": PackedVector2Array([Vector2(360, 660), Vector2(200, 660), Vector2(200, 900), Vector2(360, 900)]), "height": 1.0},
	])
	var world: RopeWorld = level.world
	_check(world.crossings.is_empty(), "no crossing to start")
	_drag(_pin_near(Vector2(360, 660)), [Vector2(360, 450)] as Array[Vector2])
	_check(world.crossings.size() == 1 and _crossing_top_names() == "blue", "blue's end dragged across red lies on top (%s)" % _crossing_top_names())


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


## Playtest bug (15 Dec): an end pulled back over the rope it lay on stayed caught - either a
## free slack loop was kept as two crossings, or a short tail left a phantom crossing.
func _test_pull_back_leaves_nothing_caught() -> void:
	print("An end pulled back over a rope is never left caught")
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	for seed in [5, 6, 17, 28, 33]:
		rng.seed = seed
		rng.randf_range(200, 520)  # unused draws: keep the recorded cases' numbers
		rng.randf_range(440, 540)
		var from: Vector2 = Vector2(rng.randf_range(200, 520), rng.randf_range(640, 800))
		_load([
			{"color": RED, "path": PackedVector2Array([Vector2(100, 600), Vector2(620, 600)]), "height": 2.0},
			{"color": BLUE, "path": PackedVector2Array([Vector2(rng.randf_range(150, 570), 250), from]), "height": 3.0},
		])
		_drag(_pin_near(from), [Vector2(rng.randf_range(150, 570), rng.randf_range(380, 540))] as Array[Vector2])
		_steps(90)
		_check(level.world.crossings.is_empty(), "case %d: released (%d crossings left)" % [seed, level.world.crossings.size()])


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
		{"color": RED, "path": PackedVector2Array([Vector2(150, 600), Vector2(360, 680), Vector2(570, 600)]), "height": 1.0},
		{"color": BLUE, "path": PackedVector2Array([Vector2(360, 400), Vector2(360, 850)]), "height": 2.0},
	])
	var world: RopeWorld = level.world
	_check(world.crossings.size() == 1, "starts with one crossing")
	# Pull blue's top end back over red, then put every pin in its slot.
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
	_load_hand_level()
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
	_load_hand_level()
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
	print("A dragged end is always drawn over the rope it crosses")
	_load(_single_crossing_specs())
	var world: RopeWorld = level.world
	var pin: Pin = _pin_near(Vector2(360, 900))
	world.grab(pin)
	var seg: PackedInt32Array = PackedInt32Array()
	var ever_under: bool = false
	for k in 60:
		pin.on_drag(Vector2(360, 900).lerp(Vector2(360, 420), minf(1.0, (k + 1) / 40.0)))
		world.step(DT)
		ever_under = ever_under or world.pin_cover(pin, seg) != null or pin.z_index != RopeRenderer.Z_TOP
	_check(not ever_under, "the held pin never goes under red")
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
	var clear: float = (red.thickness + blue.thickness) * 0.5
	_check(gap >= clear, "the U's bend lies beyond red (%.0f px from red's centre, need %.0f)" % [gap, clear])
	var spread: float = world.crossings[0].point.distance_to(world.crossings[1].point) if world.crossings.size() == 2 else 0.0
	_check(spread >= 40.0, "the wrap stays open (crossings %.0f px apart)" % spread)


func _test_lower_rope_stays_caught() -> void:
	print("The lower rope can't free itself")
	_load(_single_crossing_specs())
	var world: RopeWorld = level.world
	var blue: Rope = world.ropes[1]
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 7
	var freed: int = 0
	for i in 20:
		var pin: Pin = blue.pin_start if i % 2 == 0 else blue.pin_end
		_drag(pin, [Vector2(rng.randf_range(100, 620), rng.randf_range(250, 1000))] as Array[Vector2])
		var caught: bool = false
		for c in world.crossings:
			caught = caught or c.top == world.ropes[0]
		freed += 0 if caught else 1
	_check(freed == 0, "after 20 random drags of blue's pins, red still lies on it (freed %d times)" % freed)


func _test_weight_pin() -> void:
	print("Weight pin")
	var weight: PackedStringArray = PackedStringArray(["weight", "standard"])
	# 1. Nothing below: falls to the bottom edge. Rope has plenty of slack.
	_load([{"color": BLUE, "path": PackedVector2Array([Vector2(560, 300), Vector2(560, 700), Vector2(620, 1000)]), "height": 1.0,
		"pins": weight}])
	var world: RopeWorld = level.world
	var w: WeightPin = world.ropes[0].pin_start as WeightPin
	_check(w != null, "a level's \"weight\" pin is a WeightPin")
	_steps(240)
	_check((w.position.y > world.bounds.end.y - Pin.RADIUS - 3.0 and w.state == WeightPin.State.LANDED) or (w.slot != null and w.slot.position.y > 900.0),
		"with no rope below it falls to the bottom edge, or into a slot on the way (y %.0f)" % w.position.y)
	# 2. Held, it doesn't fall; released above a rope, it lands on it and pulls it down a little.
	_load([
		{"color": RED, "path": PackedVector2Array([Vector2(120, 700), Vector2(600, 700)]), "length": 520.0, "height": 1.0},
		{"color": BLUE, "path": PackedVector2Array([Vector2(360, 1000), Vector2(360, 700), Vector2(420, 400)]), "height": 2.0, "pins": PackedStringArray(["standard", "weight"])},
	])
	world = level.world
	var red: Rope = world.ropes[0]
	w = world.ropes[1].pin_end as WeightPin
	world.grab(w)
	w.on_drag(Vector2(360, 450))
	_steps(60)
	_check(w.position.distance_to(Vector2(360, 450)) < 3.0, "held, it stays at the finger (%s)" % w.position.round())
	var red_before: float = _lowest_near(red, 360.0)
	level._held_touch = 0
	level._drop_held()
	_steps(180)
	var red_after: float = _lowest_near(red, 360.0)
	var touch: float = Pin.RADIUS + red.thickness * 0.5
	_check(w.state != WeightPin.State.LANDED and red_after - w.position.y > touch - 3.0 and red_after - w.position.y < touch + 7.0,
		"released above red, it rests on red (pin y %.0f, red y %.0f)" % [w.position.y, red_after])
	_check(red_after - red_before > 2.0 and red_after - red_before < 80.0, "its weight pulls red down a little (%.0f px)" % (red_after - red_before))
	# 3. Its own rope goes taut: it hangs.
	_load([{"color": BLUE, "path": PackedVector2Array([Vector2(360, 200), Vector2(360, 500)]), "height": 1.0,
		"pins": PackedStringArray(["standard", "weight"])}])
	world = level.world
	w = world.ropes[0].pin_end as WeightPin
	_steps(120)
	var hang_y: float = w.position.y
	_steps(60)
	_check(w.state != WeightPin.State.LANDED and absf(w.position.y - hang_y) < 2.0 and w.position.y < 520.0,
		"a taut rope leaves it hanging in place (y %.0f, then %.0f)" % [hang_y, w.position.y])
	_check(world.ropes[0].rest_length * 1.05 > w.position.distance_to(world.ropes[0].pin_start.position), "and its rope doesn't stretch")
	# 4. Falling past a free slot locks it in.
	var slot: Slot = null
	for sl in level.slots:
		if not sl.is_top:
			slot = sl
	_load([{"color": BLUE, "path": PackedVector2Array([slot.position + Vector2(0, -700), slot.position + Vector2(-80, -400), slot.position + Vector2(0, -150)]), "height": 1.0,
		"length": 900.0, "pins": PackedStringArray(["standard", "weight"])}])
	world = level.world
	w = world.ropes[0].pin_end as WeightPin
	level.set_physics_process(true)
	for _i in 120:
		level._physics_process(DT)
	level.set_physics_process(false)
	_check(w.slot == slot, "falling onto a free slot locks it in")



## Playtest bug (17 Dec): a weight held out level from a fixed pin by its taut rope stayed
## in the air instead of swinging down under the pin.
func _test_weight_swings() -> void:
	print("A hanging weight swings down")
	var stud: Vector2 = Vector2(300, 500)
	level.build_from_specs([
		{"color": RED, "path": PackedVector2Array([Vector2(264, 760), Vector2(264, 470), Vector2(300, 464), Vector2(520, 464)]),
			"pins": PackedStringArray(["fixed", "weight"])},
	], [] as Array[Dictionary], PackedVector2Array([stud]))
	level.set_physics_process(false)
	var pin: Pin = level.world.ropes[0].pin_end
	_steps(400)
	_check(pin.position.y > stud.y + 100.0 and absf(pin.position.x - stud.x) < 110.0, "the weight swings down under the pin (at %s)" % pin.position.round())


func _test_balloon_pin() -> void:
	print("Balloon pin")
	var balloon: PackedStringArray = PackedStringArray(["standard", "balloon"])
	# Nothing above: rises to the top edge.
	_load([{"color": BLUE, "path": PackedVector2Array([Vector2(560, 1100), Vector2(200, 1100), Vector2(200, 700), Vector2(560, 700)]), "height": 1.0, "pins": balloon}])
	var world: RopeWorld = level.world
	var b: BalloonPin = world.ropes[0].pin_end as BalloonPin
	_check(b != null, "a level's \"balloon\" pin is a BalloonPin")
	_steps(360)
	_check(b.position.y < world.bounds.position.y + Pin.RADIUS + 3.0 or (b.slot != null and b.slot.position.y < 300.0),
		"with no rope above it floats to the top edge, or into a slot on the way (y %.0f)" % b.position.y)
	# A rope above stops it, without pushing the rope.
	_load([
		{"color": RED, "path": PackedVector2Array([Vector2(120, 400), Vector2(600, 400)]), "length": 520.0, "height": 1.0},
		{"color": BLUE, "path": PackedVector2Array([Vector2(360, 1100), Vector2(200, 1100), Vector2(200, 900), Vector2(360, 900), Vector2(360, 650)]), "height": 2.0, "pins": balloon},
	])
	world = level.world
	b = world.ropes[1].pin_end as BalloonPin
	_steps(240)
	var red_y: float = _lowest_near(world.ropes[0], 360.0)
	var touch: float = Pin.RADIUS + world.ropes[0].thickness * 0.5
	_check(b.state == BalloonPin.State.STOPPED and absf(b.position.y - red_y - touch) < 4.0,
		"it stops under the rope above (pin y %.0f, red y %.0f, state %d)" % [b.position.y, red_y, b.state])
	# Held, it stays put; a taut rope holds it down.
	world.grab(b)
	b.on_drag(Vector2(360, 800))
	_steps(60)
	_check(b.position.distance_to(Vector2(360, 800)) < 3.0, "held, it stays at the finger")
	world.release()
	_load([{"color": BLUE, "path": PackedVector2Array([Vector2(360, 900), Vector2(360, 600)]), "height": 1.0, "pins": balloon}])
	world = level.world
	b = world.ropes[0].pin_end as BalloonPin
	_steps(120)
	var y0: float = b.position.y
	_steps(60)
	_check(absf(b.position.y - y0) < 2.0 and y0 > 580.0, "a taut rope holds it in place (y %.0f)" % y0)


func _test_fast_drag_keeps_route() -> void:
	print("Fast drag along a long rope keeps its route")
	# Regression (P.1): the held pin used to head straight for the finger when the rope hit its
	# stretch cap, cutting corners over other ropes. Replaying this level's solution left crossings.
	var data: LevelData = LevelData.from_file("res://tests/fixtures/fast_drag_long_rope.json")
	level.apply_level_data(data)
	_steps(30)
	for step in data.solution:
		var rope: Rope = level.world.ropes[step["rope"]]
		var waypoints: Array[Vector2] = []
		for p: Vector2 in step["path"]:
			waypoints.append(p)
		_drag(rope.pin_start if step["end"] == 0 else rope.pin_end, waypoints)
		for _i in 600:
			if level.world.is_settled():
				break
			level.step_world(DT)
	_steps(240)
	_check(level.is_solved(), "fast-drag fixture solves (crossings left %d)" % level.world.crossings.size())


func _test_sticky_pin() -> void:
	print("Sticky pin")
	_load([
		{"color": RED, "path": PackedVector2Array([Vector2(150, 500), Vector2(570, 500)]), "length": 460.0, "height": 1.0},
		{"color": BLUE, "path": PackedVector2Array([Vector2(360, 1000), Vector2(200, 1000), Vector2(200, 850), Vector2(360, 850), Vector2(360, 700)]), "height": 2.0,
			"pins": PackedStringArray(["standard", "sticky"])},
	])
	var world: RopeWorld = level.world
	var red: Rope = world.ropes[0]
	var s: StickyPin = world.ropes[1].pin_end as StickyPin
	_check(s != null, "a level's \"sticky\" pin is a StickyPin")
	# Dropped away from any rope: stays put like a standard pin.
	_drag(s, [Vector2(360, 760)] as Array[Vector2])
	_check(not s.is_stuck() and s.position.distance_to(Vector2(360, 760)) < 3.0, "dropped away from ropes, it stays where dropped")
	# Dropped next to red: sticks, and follows red when red moves.
	_drag(s, [Vector2(360, 535)] as Array[Vector2])
	_check(s.is_stuck() and s.stuck_rope == red, "dropped near red, it sticks to red")
	_steps(30)
	_drag(red.pin_end, [Vector2(570, 620)] as Array[Vector2])
	_steps(60)
	var point: Vector2 = s.stuck_point()
	_check(s.position.distance_to(point) < 3.0 and red.points[s.stuck_index].y > 540.0,
		"red moves and the sticky pin moves with it (%.1f px off)" % s.position.distance_to(point))
	_check(world.is_settled(), "and the board still settles")
	# Grabbing it again detaches it.
	world.grab(s)
	_check(not s.is_stuck(), "grabbing it again detaches it")
	world.release()


func _test_elastic_rope() -> void:
	print("Elastic rope")
	_load([{"color": BLUE, "path": PackedVector2Array([Vector2(200, 600), Vector2(400, 600)]), "height": 1.0, "elastic": true}])
	var world: RopeWorld = level.world
	var rope: Rope = world.ropes[0]
	_check(rope.elastic and rope.thickness < Level.ROPE_THICKNESS, "an elastic rope is elastic and a little thinner")
	world.grab(rope.pin_end)
	for k in 60:
		rope.pin_end.on_drag(Vector2(400, 600).lerp(Vector2(520, 600), float(k + 1) / 60.0))
		world.step(DT)
	_steps(30)
	var held_stretch: float = world.stretch_of(rope)
	_check(held_stretch > 1.4 and held_stretch <= Rope.ELASTIC_MAX_STRETCH + 0.03, "it stretches up to 1.5x under a pull (%.2fx)" % held_stretch)
	world.grab(rope.pin_end)
	rope.pin_end.on_drag(Vector2(640, 600))
	_steps(60)
	_check(world.stretch_of(rope) <= Rope.ELASTIC_MAX_STRETCH + 0.03, "but no further (%.2fx)" % world.stretch_of(rope))
	world.release()
	_steps(180)
	_check(world.stretch_of(rope) < 1.05, "let go, it springs back (%.2fx)" % world.stretch_of(rope))
	_check(rope.pin_end.position.x < 520.0, "pulling its free end back (x %.0f)" % rope.pin_end.position.x)
	# A normal rope doesn't stretch.
	_load([{"color": RED, "path": PackedVector2Array([Vector2(200, 600), Vector2(400, 600)]), "height": 1.0}])
	world = level.world
	world.grab(world.ropes[0].pin_end)
	world.ropes[0].pin_end.on_drag(Vector2(520, 600))
	_steps(60)
	_check(world.stretch_of(world.ropes[0]) < 1.05, "a normal rope still doesn't stretch (%.2fx)" % world.stretch_of(world.ropes[0]))
	world.release()


func _test_anchor() -> void:
	print("Fixed anchor pin")
	var stud: Vector2 = Vector2(360, 700)
	var path: PackedVector2Array = PackedVector2Array([Vector2(150, 600), Vector2(360, 420), Vector2(570, 600)])
	level.build_from_specs([{"color": RED, "path": path, "height": 1.0}], [], PackedVector2Array([stud]))
	var world: RopeWorld = level.world
	_steps(60)
	var a: Pin = world.ropes[0].pin_start
	var b: Pin = world.ropes[0].pin_end
	_drag(a, [Vector2(150, 820)])
	_drag(b, [Vector2(570, 820)])
	var closest: float = INF
	var mid_y: float = 0.0
	for p in world.ropes[0].points:
		closest = minf(closest, p.distance_to(stud))
		if absf(p.x - stud.x) < 8.0:
			mid_y = p.y
	_check(mid_y < stud.y and closest > Pin.RADIUS + world.ropes[0].thickness * 0.5 - 4.0,
		"a rope dragged down over an anchor wraps round it (rope y %.0f, closest %.0f)" % [mid_y, closest])
	_check(world.anchors.size() == 1 and world.anchors[0].position == stud and not world.anchors[0].can_grab(), "the anchor never moves and can't be grabbed")
	_drag(a, [stud])
	_check(a.position.distance_to(stud) >= Pin.RADIUS * 2.0 - 1.0, "a dragged pin can't sit on an anchor")
	level.reset_level()
	_check(level.world.anchors.size() == 1, "Reset keeps the anchors")
	var d: Dictionary = {"version": 2, "star_times": [30, 60], "anchors": [[360, 700]],
		"slots": [{"color": "red", "at": [200, 200]}, {"color": "red", "at": [500, 200]}],
		"ropes": [{"color": "red", "path": [[200, 400], [500, 400]]}]}
	var data: LevelData = LevelData.from_dict(d)
	_check(data.is_valid() and LevelData.from_dict(data.to_dict()).anchors == data.anchors, "level files keep anchors")


func _test_fixed_end() -> void:
	print("Rope fixed at one end")
	var d: Dictionary = {"version": 2, "star_times": [30, 60],
		"slots": [{"color": "red", "at": [500, 1000]}],
		"ropes": [{"color": "red", "pins": ["fixed", "standard"], "path": [[200, 400], [500, 700]]}]}
	var data: LevelData = LevelData.from_dict(d)
	_check(data.is_valid(), "a fixed-end rope needs only one slot (%s)" % ", ".join(data.errors))
	var both: Dictionary = d.duplicate(true)
	both["ropes"][0]["pins"] = ["fixed", "fixed"]
	_check(not LevelData.from_dict(both).is_valid(), "both ends fixed is rejected")
	level.apply_level_data(data)
	var world: RopeWorld = level.world
	_steps(60)
	var stud: Pin = world.ropes[0].pin_start
	var at: Vector2 = stud.position
	world.grab(stud)
	_check(world.held_pin == null and not level.is_solved(), "the fixed end can't be grabbed")
	var free_pin: Pin = world.ropes[0].pin_end
	_drag(free_pin, [level.slots[0].position])
	_steps(120)
	_check(stud.position == at and level.is_solved(), "one pin in its slot solves it; the fixed end never moved")


func _test_mirror_pin() -> void:
	print("Mirror pin")
	_load([{"color": BLUE, "path": PackedVector2Array([Vector2(150, 700), Vector2(560, 700)]), "length": 600.0, "height": 1.0,
		"pins": PackedStringArray(["mirror", "standard"])}])
	var world: RopeWorld = level.world
	_steps(60)
	var pin: Pin = world.ropes[0].pin_start
	_check(pin is MirrorPin, "a level's \"mirror\" pin is a MirrorPin")
	var from: Vector2 = pin.position
	world.grab(pin)
	pin.on_drag(from + Vector2(-60, -90))
	_steps(60)
	_check(pin.position.distance_to(from + Vector2(60, 90)) < 3.0, "dragged left and up, it goes right and down (%s from %s)" % [pin.position, from])
	world.release()
	_steps(30)
	_check(pin.position.distance_to(from + Vector2(60, 90)) < 3.0, "released, it stays there")


func _test_ghost_rope() -> void:
	print("Ghost rope")
	var d: Dictionary = {"version": 2, "star_times": [30, 60],
		"slots": [{"color": "red", "at": [200, 500]}, {"color": "red", "at": [520, 500]},
			{"color": "blue", "at": [100, 1000]}, {"color": "blue", "at": [620, 1000]}],
		"ropes": [{"color": "red", "type": "ghost", "path": [[200, 700], [520, 700]]},
			{"color": "blue", "length": 700, "path": [[60, 850], [660, 850]]}]}
	var data: LevelData = LevelData.from_dict(d)
	_check(data.is_valid(), "a ghost rope parses (%s)" % ", ".join(data.errors))
	level.apply_level_data(data)
	var world: RopeWorld = level.world
	var red: Rope = world.ropes[0]
	_steps(60)
	_drag(red.pin_start, [level.slots[0].position])
	_drag(red.pin_end, [level.slots[1].position])
	_steps(120)
	_check(red.ghost and red.pin_start.slot != null and red.pin_end.slot != null and not red.falling, "placed clear of everything it stays in its slots")
	world.grab(world.ropes[1].pin_end)
	world.ropes[1].pin_end.on_drag(Vector2(360, 500))
	for i in 120:
		level.step_world(DT)
		if red.falling:
			break
	_check(red.falling and red.pin_start.slot == null and level.slots[0].occupant == null, "touched, it leaves its slots and falls")
	world.release()
	_steps(180)
	var lowest: float = 0.0
	for p in red.points:
		lowest = maxf(lowest, p.y)
	_check(not red.falling and lowest > world.bounds.end.y - 80.0, "it lands at the bottom (y %.0f)" % lowest)
	world.grab(red.pin_start)
	_check(world.held_pin == red.pin_start, "and can be picked up again")
	world.release()


func _test_playtest_log() -> void:
	print("Playtest log")
	PlaytestLog.path = "user://smoke_playtest.csv"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PlaytestLog.path))
	PlaytestLog.write(3, "reset", 12.5, 4, 0)
	PlaytestLog.write(3, "won", 40.0, 9, 1)
	var lines: PackedStringArray = FileAccess.get_file_as_string(PlaytestLog.path).strip_edges().split("\n")
	_check(lines.size() == 3 and lines[0] == PlaytestLog.HEADER and lines[2].ends_with(",3,won,40.0,9,1"), "debug builds log each attempt as a CSV line")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PlaytestLog.path))
	PlaytestLog.path = ""


func _test_progress() -> void:
	print("Progress")
	var path: String = "user://smoke_progress.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var p: Progress = Progress.load_from(path)
	_check(p.is_unlocked(0) and not p.is_unlocked(1) and p.total_stars() == 0, "fresh: only level 1 is open")
	_check(p.record_win(0, 80.0, 2), "first win of level 1 is new")
	_check(not p.record_win(0, 40.0, 3) and p.stars_for(0) == 3, "a better replay keeps the best stars")
	p.record_win(0, 200.0, 1)
	_check(p.stars_for(0) == 3 and is_equal_approx(p.best_times[0], 40.0), "a worse replay doesn't lower them")
	_check(p.is_unlocked(1) and not p.is_unlocked(2) and p.next_unplayed(10) == 1, "winning level 1 opens level 2")
	p.haptics_on = false
	p.save()
	var q: Progress = Progress.load_from(path)
	_check(q.stars_for(0) == 3 and q.is_unlocked(1) and not q.haptics_on and q.music_on, "progress and settings survive a save and load")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _test_game_shell() -> void:
	print("Game shell")
	var path: String = "user://smoke_game.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	level.set_active(false)
	var game: Game = (load("res://scenes/main.tscn") as PackedScene).instantiate() as Game
	game.progress_path = path
	root.add_child(game)
	var lv: Level = game.level
	_check(game.is_home() and not lv.visible and lv.process_mode == Node.PROCESS_MODE_DISABLED, "starts on the home screen, play screen stopped")
	_check(game.home.path.level_count == Level.level_count(), "the path shows every level (%d)" % Level.level_count())
	_check(not game.home.path.tap(1), "level 2 is locked at first")
	_check(game.home.path.tap(0) and not game.is_home() and lv.visible and lv.level_index == 0, "tapping level 1 plays it")
	lv.set_paused(true)
	_check(lv.paused and lv._pause.visible, "pause opens the pause menu")
	var t0: float = lv.elapsed
	lv.timer_started = true
	lv._physics_process(DT)
	_check(lv.elapsed == t0, "the timer stops while paused")
	_check(not lv._pause.is_showing_help(), "How to play never opens by itself")
	lv.set_paused(false)
	_check(not lv.paused and not lv._pause.visible, "Resume closes it")
	lv.level_won.emit(0, 50.0, 3)
	_check(game.progress.is_unlocked(1) and Progress.load_from(path).stars_for(0) == 3, "a win is saved and opens level 2")
	lv.home_requested.emit()
	_check(game.is_home() and not lv.visible, "Levels goes back home")
	_check(game.home.path.tap(1) and lv.level_index == 1, "level 2 can now be played")
	game.show_home()
	game.settings.open(game.progress)
	game.settings._toggle("haptics")
	_check(not Haptics.enabled and not game.progress.haptics_on, "the haptics toggle turns haptics off")
	game.settings._toggle("haptics")
	game.sound._started = true
	game.settings._toggle("music")
	_check(not game.sound.music_on and not game.sound._music.playing, "the music toggle stops the music")
	game.settings._toggle("music")
	game.settings._toggle("debug_all_open")
	_check(game.home.path.tap(Level.level_count() - 1), "debug builds: 'all levels open' lets any level be played")
	game.settings._toggle("debug_all_open")
	game.show_home()
	game.settings.close()
	_check(Haptics.enabled and Progress.load_from(path).haptics_on, "and back on, saved")
	root.remove_child(game)
	game.free()
	level.set_active(true)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _test_cosmetics() -> void:
	print("Cosmetics")
	var p: Progress = Progress.load_from("user://smoke_cosmetics.cfg")
	_check(Cosmetics.is_owned("board_clean", p) and not Cosmetics.is_owned("board_paper", p) and not Cosmetics.is_owned("board_neon", p),
		"free looks are owned; milestone and ad looks aren't yet")
	_check(Cosmetics.unlock_hint("board_paper", p) == "Win level 15" and Cosmetics.unlock_hint("board_neon", p) == "Watch an ad", "locked looks say how to get them")
	p.equipped["board"] = "board_paper"
	_check(Cosmetics.equipped("board", p) == "board_clean", "a look that isn't owned can't be in use")
	p.record_win(14, 60.0, 2)
	_check(Cosmetics.equipped("board", p) == "board_paper", "winning level 15 unlocks the Paper board")
	Look.apply(p)
	_check(Look.board == Look.BOARDS["board_paper"]["bg"] and Look.paper_grain, "Look follows the equipped board")
	Look.reset()
	for it in Cosmetics.ITEMS:
		_check(it["unlock"] == "free" or it["unlock"] == "ad" or (it["unlock"] as String).begins_with("level:"), "%s unlocks by level, for free or by a (cosmetic-only) ad" % it["id"])


func _test_ads() -> void:
	print("Ads (fake provider)")
	var ads: Node = root.get_node_or_null("AdManager")
	var store: Node = root.get_node_or_null("Store")
	_check(ads != null and store != null, "AdManager and Store autoloads are running")
	if ads == null or store == null:
		return
	store.save_path = "user://smoke_store.cfg"
	store.debug_reset()
	ads.provider.instant = true
	ads._wins = 0
	ads._last_shown = 0.0
	ads._due = false
	ads.now_override = 30.0
	ads.on_level_won(1, false)
	ads.on_level_won(2, false)
	ads.on_level_won(3, false)
	_check(not ads.is_interstitial_due(), "no interstitial in the first %d seconds of a session" % int(ads.min_seconds))
	ads.now_override = 400.0
	ads.on_level_won(4, false)
	_check(ads.is_interstitial_due(), "one is due after %d wins and %d s" % [ads.wins_between, int(ads.min_seconds)])
	_check(ads.show_due_interstitial() and not ads.is_interstitial_due(), "it shows when the player leaves the win card, once")
	ads.now_override = 600.0
	ads.on_level_won(5, false)
	ads.on_level_won(6, false)
	_check(not ads.is_interstitial_due(), "not again before %d more wins" % ads.wins_between)
	ads.on_level_won(15, true)
	_check(not ads.is_interstitial_due(), "never on a milestone level")
	ads.now_override = 450.0
	ads.on_level_won(16, false)
	_check(not ads.is_interstitial_due(), "never within %d s of the last one" % int(ads.min_seconds))
	ads.set_banner_visible(true)
	_check(ads.is_banner_visible(), "the banner shows")
	store.buy_remove_ads()
	_check(store.ads_removed and not ads.is_banner_visible(), "Remove Ads hides the banner")
	ads.now_override = 2000.0
	for k in 4:
		ads.on_level_won(20 + k, false)
	_check(not ads.is_interstitial_due(), "and stops interstitials")
	var granted: Array[String] = []
	var on_grant: Callable = func(id: String) -> void: granted.append(id)
	ads.cosmetic_reward_granted.connect(on_grant)
	ads._pending_cosmetic = "board_neon"
	ads.provider.rewarded_finished.emit(true)
	ads._pending_cosmetic = "pin_gem"
	ads.provider.rewarded_finished.emit(false)
	_check(granted.size() == 1 and granted[0] == "board_neon", "rewarded ads still work with ads removed; closing early gives nothing")
	ads.cosmetic_reward_granted.disconnect(on_grant)
	_test_ads_failsafe(ads, store)
	store.debug_reset()
	ads.set_banner_visible(false)
	ads.now_override = -1.0
	ads.provider.instant = false
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://smoke_store.cfg"))
	store.save_path = store.SAVE_PATH
	store.load_state()


func _test_ads_failsafe(ads: Node, store: Node) -> void:
	_check(ads.provider_kind(true, false) == "admob" and ads.provider_kind(true, true) == "admob", "plugin present: AdMob provider")
	_check(ads.provider_kind(false, true) == "fake" and ads.provider_kind(false, false) == "none", "no plugin: fake in debug, none in release")
	_check(not Consent.ads_allowed(false, true, false) and Consent.ads_allowed(false, false, true), "release without UMP never allows ads; debug does")
	_check(Consent.ads_allowed(true, true, false) and not Consent.ads_allowed(true, false, true), "with UMP its answer decides")
	var p: AdMobProvider = AdMobProvider.new()
	root.add_child(p)
	var closed: Array[bool] = []
	var rewards: Array[bool] = []
	p.interstitial_closed.connect(func() -> void: closed.append(true))
	p.rewarded_finished.connect(func(g: bool) -> void: rewards.append(g))
	p.set_banner_visible(true)
	p.show_interstitial()
	p.show_rewarded()
	_check(not p.is_banner_visible() and not p.is_live(), "inert provider: no banner, not live")
	p.free()
	var cfg: Variant = JSON.parse_string(FileAccess.get_file_as_string(AdManager.CONFIG_PATH))
	_check(cfg is Dictionary and cfg["wins_between_interstitials"] == ads.wins_between and int(cfg["min_seconds_between_interstitials"]) == int(ads.min_seconds), "pacing comes from ads_config.json")
	for k in ["banner", "interstitial", "rewarded"]:
		_check(str(ads.admob_units.get(k, "")).begins_with("ca-app-pub-3940256099942544/"), "%s unit is Google's test ID" % k)
	_check(store.owns_remove_ads([{"products": ["remove_ads"], "purchase_state": 1}]), "a completed purchase grants Remove Ads")
	_check(not store.owns_remove_ads([{"products": ["remove_ads"], "purchase_state": 2}, {"products": ["other"], "purchase_state": 1}, {}]), "pending or other products do not")
	store.debug_reset()
	store.on_purchases([{"products": ["remove_ads"], "purchase_state": 1, "is_acknowledged": true}])
	_check(store.ads_removed, "restore from owned purchases sets ads_removed")


## Lowest (largest y) point of `rope` within 40 px of x.
func _lowest_near(rope: Rope, x: float) -> float:
	var y: float = -INF
	for p in rope.points:
		if absf(p.x - x) < 40.0:
			y = maxf(y, p.y)
	return y


## The level editor adds a rope and slots, re-finds crossings, and edits survive a Reset.
func _test_dev_editor() -> void:
	print("dev editor")
	var editor: DevEditor = null
	for c in level.get_children():
		if c is DevEditor:
			editor = c
	if editor == null:
		_check(false, "debug builds have a level editor")
		return
	level.load_level(2)
	editor.enter()
	var d: LevelData = level.data
	var ropes: int = d.ropes.size()
	d.ropes.append({"type": "normal", "color": "blue", "path": PackedVector2Array([Vector2(100, 500), Vector2(600, 520)]),
		"length": 0.0, "pins": PackedStringArray(["standard", "standard"])})
	d.slots.append({"color": "blue", "at": Vector2(100, 500)})
	d.slots.append({"color": "blue", "at": Vector2(600, 520)})
	editor.commit()
	_check(level.world.ropes.size() == ropes + 1 and editor.problems().is_empty(), "a rope drawn in the editor is on the board and valid")
	editor.selected_rope = 0
	editor.set_rope_type("elastic")
	_check(level.world.ropes[0].elastic and absf(level.world.ropes[0].rest_length * Level.ELASTIC_FIT - DevEditor.path_length(d.ropes[0]["path"])) < 12.0,
			"an elastic rope drawn by hand is laid stretched")
	editor.exit()
	level.load_level(4)
	level.reset_level()
	_check(level.data != null, "Reset keeps the level data")
