extends SceneTree
## Headless smoke test for the Phase 1 prototype. Drives pins by script and checks
## crossings, the lift rule, fixed length and the win check.
## Run: godot --headless --path new-game-project -s res://tests/smoke_test.gd

const DT: float = 1.0 / 60.0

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


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok   ", msg)
	else:
		failures += 1
		print("  FAIL ", msg)


func _steps(n: int) -> void:
	for _i in n:
		level.world.step(DT)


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


## Grab a pin, drag it to `target` over ~0.7 s, release (with slot snap).
func _drag(pin: Pin, target: Vector2) -> float:
	var world: RopeWorld = level.world
	world.grab(pin)
	var start: Vector2 = pin.position
	var worst: float = 0.0
	for k in 40:
		pin.on_drag(start.lerp(target, float(k + 1) / 40.0))
		world.step(DT)
		worst = maxf(worst, _max_stretch())
	_steps(20)
	level._held_touch = 0
	level._drop_held()
	return worst


func _run() -> void:
	var world: RopeWorld = level.world
	var red: Rope = world.ropes[0]
	var blue: Rope = world.ropes[1]

	print("Initial state")
	_check(world.crossings.size() == 2, "two crossings at start (got %d)" % world.crossings.size())
	for c in world.crossings:
		var expect: Rope = red if c.point.y < 600.0 else blue
		_check(c.top == expect, "crossing at y=%.0f has %s on top" % [c.point.y, "red" if expect == red else "blue"])

	_steps(180)
	_check(world.crossings.size() == 2, "crossings persist while idle (got %d)" % world.crossings.size())
	_check(_max_stretch() < 1.03, "ropes keep length while idle (max stretch %.3f)" % _max_stretch())
	_check(world.is_settled(), "board settles (max v %.3f)" % world.max_point_speed())
	_check(not level.is_solved(), "not solved at start")

	print("Lift rule")
	var blue_top: Pin = _pin_near(Vector2(290, 330))
	var heights_before: Array[float] = [red.base_height, blue.base_height]
	world.grab(blue_top)
	var upper: Crossing = null
	for c in world.crossings:
		if c.point.y < 600.0:
			upper = c
	_check(upper != null and upper.top == red, "grabbing blue's end does not flip the upper crossing (red stays on top)")
	_check(red.base_height == heights_before[0] and blue.base_height == heights_before[1], "grabbing does not change rope draw order")
	world.release()
	_steps(30)

	print("Pulling past rope length")
	var red_start: Pin = _pin_near(Vector2(170, 470))
	world.grab(red_start)
	var worst: float = 0.0
	for k in 90:
		red_start.on_drag(Vector2(700, 100))
		world.step(DT)
		worst = maxf(worst, red.stretch_ratio())
	_check(worst < RopeWorld.MAX_STRETCH + 0.03, "taut rope does not stretch (worst %.3f)" % worst)
	world.release()
	level.build_level()
	level.set_physics_process(false)

	print("Solve: red top-left -> bottom-middle, blue top-middle -> bottom")
	var w1: float = _drag(_pin_near(Vector2(290, 330)), Vector2(285, 160))
	print("    after blue top: crossings %d" % world.crossings.size())
	var w2: float = _drag(_pin_near(Vector2(330, 990)), Vector2(435, 1060))
	print("    after blue bottom: crossings %d" % world.crossings.size())
	var w3: float = _drag(_pin_near(Vector2(170, 470)), Vector2(135, 160))
	print("    after red top: crossings %d" % world.crossings.size())
	var w4: float = _drag(_pin_near(Vector2(170, 800)), Vector2(285, 1060))
	print("    after red bottom: crossings %d" % world.crossings.size())
	_steps(240)
	_check(maxf(maxf(w1, w2), maxf(w3, w4)) < RopeWorld.MAX_STRETCH + 0.03, "no stretching while dragging (worst %.3f)" % maxf(maxf(w1, w2), maxf(w3, w4)))
	var in_slots: int = 0
	for pin in world.pins:
		if pin.is_in_matching_slot():
			in_slots += 1
	_check(in_slots == 4, "all four pins in matching slots (got %d)" % in_slots)
	_check(world.crossings.is_empty(), "no crossings left (got %d)" % world.crossings.size())
	_check(level.is_solved(), "level reports solved")
	_check(level.moves == 4, "4 moves counted (got %d)" % level.moves)

	print("Reset")
	level.build_level()
	_check(level.moves == 0 and world.crossings.size() == 2, "reset restores the start state")
