extends SceneTree
## Performance check (roadmap 1.6): the 6-rope stress layout (Level.stress_specs, ~30 points
## per rope by default) with a pin being dragged the whole time. Reports the rope
## simulation's time per frame. A regression guard for the machine it runs on: fails if the
## average step takes more than half a 60 fps frame. The real target is a low-end phone;
## check that on device with the debug overlay (F3) and the stress layout (F4).
## Run: godot --headless --path new-game-project -s res://tests/perf_test.gd [-- --span=600]

const DT: float = 1.0 / 60.0
const FRAMES: int = 600
const BUDGET_MS: float = 1000.0 / 60.0 * 0.5

var _ran: bool = false


func _initialize() -> void:
	var level: Level = (load("res://scenes/level.tscn") as PackedScene).instantiate() as Level
	root.add_child(level)


func _process(_delta: float) -> bool:
	if _ran:
		return true
	_ran = true
	var level: Level = root.get_child(root.get_child_count() - 1) as Level
	level.set_physics_process(false)
	var span: float = 270.0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--span="):
			span = float(arg.substr(7))
	level.build_from_specs(Level.stress_specs(span))
	var world: RopeWorld = level.world
	var points: int = 0
	for rope in world.ropes:
		points += rope.point_count()
	print("ropes %d, points %d, crossings %d" % [world.ropes.size(), points, world.crossings.size()])

	var times: PackedFloat32Array = PackedFloat32Array()
	var pin_index: int = 0
	var awake_total: int = 0
	var centre: Vector2 = Vector2.ZERO
	for f in FRAMES:
		# Every 60 frames grab the next pin and sweep it once round a 60 px circle.
		if f % 60 == 0:
			world.release()
			var pin: Pin = world.pins[pin_index % world.pins.size()]
			pin_index += 5
			world.grab(pin)
			centre = pin.position - Vector2(60.0, 0.0)
		var phase: float = float(f % 60 + 1) / 60.0 * TAU
		world.held_pin.on_drag(centre + Vector2(cos(phase), sin(phase)) * 60.0)
		world.step(DT)
		times.append(float(world.last_step_usec) / 1000.0)
		for rope in world.ropes:
			if world.is_rope_awake(rope):
				awake_total += 1
	world.release()

	var sorted: PackedFloat32Array = times.duplicate()
	sorted.sort()
	var total: float = 0.0
	for t in times:
		total += t
	var avg: float = total / float(times.size())
	var p95: float = sorted[int(sorted.size() * 0.95)]
	var worst: float = sorted[sorted.size() - 1]
	print("step ms: avg %.2f  p95 %.2f  max %.2f  (crossings now %d, ropes awake on average %.1f)" % [avg, p95, worst, world.crossings.size(), float(awake_total) / FRAMES])
	var ok: bool = avg <= BUDGET_MS
	print("PERF TEST: %s (budget %.1f ms avg on this machine)" % ["PASS" if ok else "FAIL", BUDGET_MS])
	quit(0 if ok else 1)
	return true
