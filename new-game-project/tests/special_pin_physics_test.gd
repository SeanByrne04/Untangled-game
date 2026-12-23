extends SceneTree
## Roadmap 4.7: hang (weight pin) and float (balloon pin) situations must rest without jitter,
## and a rope must not pull through a 72 px pin gap (centre to centre, the slot gap).
## Run: godot --headless --path new-game-project -s res://tests/special_pin_physics_test.gd

const DT: float = 1.0 / 60.0
const RED: Color = Level.RED
const BLUE: Color = Level.BLUE
## Largest per-frame move (px) of any rope node or pin once settled.
const JITTER_LIMIT: float = 0.5
const GAP: float = 72.0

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
	PlaytestLog.path = ""
	_test_hang()
	_test_float()
	_test_gap()
	print("SPECIAL PIN PHYSICS TEST: %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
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
		level.step_world(DT)


func _build(specs: Array[Dictionary], studs: PackedVector2Array = PackedVector2Array()) -> void:
	level.build_from_specs(specs, [] as Array[Dictionary], studs)
	level.set_physics_process(false)


func _snapshot() -> PackedVector2Array:
	var all: PackedVector2Array = PackedVector2Array()
	for rope in level.world.ropes:
		all.append_array(rope.points)
	for pin in level.world.pins:
		all.append(pin.position)
	return all


## Settles, then returns the largest single-frame move of any node over the next 120 frames.
func _jitter(settle: int = 400) -> float:
	_steps(settle)
	var worst: float = 0.0
	var prev: PackedVector2Array = _snapshot()
	for _i in 120:
		_steps(1)
		var cur: PackedVector2Array = _snapshot()
		for k in cur.size():
			worst = maxf(worst, cur[k].distance_to(prev[k]))
		prev = cur
	return worst


func _check_still(label: String) -> void:
	var j: float = _jitter()
	_check(j < JITTER_LIMIT, "%s: no jitter once settled (max %.3f px/frame)" % [label, j])


func _test_hang() -> void:
	print("Hang (weight)")
	# 1. Hangs taut from a standard pin.
	_build([{"color": BLUE, "path": PackedVector2Array([Vector2(360, 200), Vector2(360, 500)]), "height": 1.0,
		"pins": PackedStringArray(["standard", "weight"])}])
	_check_still("weight hanging taut")
	# 2. Draped over a fixed pin (stud): the rope rests on it with the weight swung below.
	var stud: Vector2 = Vector2(300, 500)
	_build([{"color": RED, "path": PackedVector2Array([Vector2(264, 760), Vector2(264, 470), Vector2(300, 464), Vector2(520, 464)]),
		"pins": PackedStringArray(["fixed", "weight"])}], PackedVector2Array([stud]))
	_check_still("rope draped on a resting pin")
	# 3. Weight resting on top of another rope.
	_build([
		{"color": RED, "path": PackedVector2Array([Vector2(120, 700), Vector2(600, 700)]), "length": 520.0, "height": 1.0},
		{"color": BLUE, "path": PackedVector2Array([Vector2(360, 1000), Vector2(360, 700), Vector2(420, 400)]), "height": 2.0, "pins": PackedStringArray(["standard", "weight"])},
	])
	_check_still("weight resting on a rope")


func _test_float() -> void:
	print("Float (balloon)")
	var balloon: PackedStringArray = PackedStringArray(["standard", "balloon"])
	# 1. Held taut from below.
	_build([{"color": BLUE, "path": PackedVector2Array([Vector2(360, 900), Vector2(360, 600)]), "height": 1.0, "pins": balloon}])
	_check_still("balloon held by a taut rope")
	# 2. Stopped under a rope above it.
	_build([
		{"color": RED, "path": PackedVector2Array([Vector2(120, 400), Vector2(600, 400)]), "length": 520.0, "height": 1.0},
		{"color": BLUE, "path": PackedVector2Array([Vector2(360, 1100), Vector2(200, 1100), Vector2(200, 900), Vector2(360, 900), Vector2(360, 650)]), "height": 2.0, "pins": balloon},
	])
	_check_still("balloon stopped under a rope")
	# 3. Rope draped under a fixed pin, balloon pulling it up against the pin.
	var stud: Vector2 = Vector2(360, 500)
	_build([{"color": RED, "path": PackedVector2Array([Vector2(200, 900), Vector2(300, 560), Vector2(360, 540), Vector2(420, 560), Vector2(520, 400)]),
		"pins": PackedStringArray(["standard", "balloon"])}], PackedVector2Array([stud]))
	_check_still("rope pressed against a pin by a balloon")


## A bight of slack rope lies on top of two fixed pins GAP apart, with a weight on each end
## hanging outside them: the weights pull the bight down at the gap. (Mirrored with balloons.)
## No rope segment may cross the line between the pins. A rope can only enter a gap as a
## bight like this; a pin is wider than the gap, so it can never be pulled through.
func _test_gap() -> void:
	print("72 px gap")
	var left: Vector2 = Vector2(360.0 - GAP * 0.5, 640)
	var right: Vector2 = Vector2(360.0 + GAP * 0.5, 640)
	var studs: PackedVector2Array = PackedVector2Array([left, right])
	_build([{"color": BLUE, "path": PackedVector2Array([Vector2(330, 300), Vector2(360, 580), Vector2(390, 300)]),
		"height": 1.0, "pins": PackedStringArray(["weight", "weight"])}], studs)
	_check(not _run_crossing(left, right), "weights pulling a bight cannot drag it down through the gap")
	_build([{"color": BLUE, "path": PackedVector2Array([Vector2(330, 980), Vector2(360, 700), Vector2(390, 980)]),
		"height": 1.0, "pins": PackedStringArray(["balloon", "balloon"])}], studs)
	_check(not _run_crossing(left, right), "balloons pulling a bight cannot drag it up through the gap")


## Runs 15 s, true if the rope crosses the gap line at any frame (a balloon leaves nothing
## to see at the end once it has pulled the rope clean through).
func _run_crossing(left: Vector2, right: Vector2) -> bool:
	for _i in 900:
		_steps(1)
		if _crossed(left, right):
			return true
	return false


## True if any rope segment crosses the line between the two pins' centres.
func _crossed(left: Vector2, right: Vector2) -> bool:
	var pts: PackedVector2Array = level.world.ropes[0].points
	for k in range(pts.size() - 1):
		if Geometry2D.segment_intersects_segment(pts[k], pts[k + 1], left, right) != null:
			print("    segment ", k, " crosses the gap: ", pts[k], pts[k + 1])
			return true
	return false
