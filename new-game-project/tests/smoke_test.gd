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
	_test_default_level()
	_test_taps()
	_test_taut()
	_test_slide_under()
	_test_pull_out_from_under()
	_test_drag_over_makes_top()
	_test_no_sideways_escape()
	_test_win()
	_test_smooth()


# --- Helpers ---------------------------------------------------------------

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
		names.append("red" if c.top.color == RED else "blue")
	return ",".join(names)


func _single_crossing_specs() -> Array[Dictionary]:
	return [
		{"color": RED, "path": PackedVector2Array([Vector2(100, 600), Vector2(620, 600)]), "height": 2.0},
		{"color": BLUE, "path": PackedVector2Array([Vector2(360, 300), Vector2(360, 900)]), "height": 1.0},
	]


# --- Tests -----------------------------------------------------------------

func _test_default_level() -> void:
	print("Default level")
	level.build_from_specs(Level.default_specs())
	level.set_physics_process(false)
	var world: RopeWorld = level.world
	var red: Rope = world.ropes[0]
	var blue: Rope = world.ropes[1]
	_check(world.crossings.size() == 2, "two crossings at start (got %d)" % world.crossings.size())
	for c in world.crossings:
		var expect: Rope = red if c.point.y < 600.0 else blue
		_check(c.top == expect, "crossing at y=%.0f has %s on top" % [c.point.y, "red" if expect == red else "blue"])
	_steps(180)
	_check(world.crossings.size() == 2, "crossings persist while idle (got %d)" % world.crossings.size())
	_check(_max_stretch() < 1.03, "ropes keep length while idle (max stretch %.3f)" % _max_stretch())
	_check(world.is_settled(), "board settles (max v %.3f)" % world.max_point_speed())
	_check(not level.is_solved(), "not solved at start")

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
	level.build_from_specs(Level.default_specs())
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
	_check(_snapshot() == before, "tap changes no heights, crossings, draw order or moves")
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
	_touch(pin.position, false)
	_check(level.moves == 1, "a real drag counts as one move (got %d)" % level.moves)


func _test_taut() -> void:
	print("Fixed length")
	level.build_from_specs(Level.default_specs())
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
	# Red's end may legitimately go over blue on the way (dragged rope on top); the two
	# original crossings must keep their tops.
	_check(_crossing_top_names().begins_with("red,blue") or _crossing_top_names().begins_with("blue,red"), "taut pull keeps the original crossings and tops (%s)" % _crossing_top_names())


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
	_drag(_pin_near(Vector2(360, 850)), [Vector2(435, 1060)] as Array[Vector2])
	# Red is only 450 long: walk it up one end at a time so each move is in reach.
	_drag(_pin_near(Vector2(570, 600)), [Vector2(435, 300)] as Array[Vector2])
	_drag(_pin_near(Vector2(150, 600)), [Vector2(135, 160)] as Array[Vector2])
	_drag(_pin_near(Vector2(435, 300)), [Vector2(435, 160)] as Array[Vector2])
	_steps(240)
	var in_slots: int = 0
	for pin in world.pins:
		if pin.is_in_matching_slot():
			in_slots += 1
	_check(in_slots == 4, "all four pins in matching slots (got %d)" % in_slots)
	_check(world.crossings.is_empty(), "no crossings (got %d)" % world.crossings.size())
	_check(level.is_solved(), "level reports solved")
	_check(level.moves == 6, "6 moves counted (got %d)" % level.moves)
	level.build_level()
	_check(level.moves == 0 and world.crossings.size() == 1, "Reset restores this layout")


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
	level.build_from_specs(Level.default_specs())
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
	parts.append(str(level.moves))
	return ";".join(parts)
