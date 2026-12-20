extends SceneTree
## Replays a level's stored solution in the real physics and prints every pin after each drag.
## Run: godot --headless --path new-game-project -s res://tools/replay_trace.gd -- res://path/level.json [--uniform]

const DT: float = 1.0 / 60.0

var level: Level
var done: bool = false


func _initialize() -> void:
	PlaytestLog.path = ""
	level = (load("res://scenes/level.tscn") as PackedScene).instantiate() as Level
	root.add_child(level)


func _steps(n: int) -> void:
	for _i in n:
		level.step_world(DT)


func _dump(label: String) -> void:
	var parts: PackedStringArray = PackedStringArray()
	for r in level.world.ropes:
		parts.append("%s(%d,%d)-(%d,%d)" % [r.color_name if "color_name" in r else "?", r.pin_start.position.x, r.pin_start.position.y, r.pin_end.position.x, r.pin_end.position.y])
	print(label, " crossings ", level.world.crossings.size(), " ", " ".join(parts))


func _process(_d: float) -> bool:
	if done:
		return true
	done = true
	var path: String = ""
	for a in OS.get_cmdline_user_args():
		if not a.begins_with("--"):
			path = a
	var data: LevelData = LevelData.from_file(path)
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	var variant: String = OS.get_environment("VAR")
	var solution: Array = (raw["variants"][int(variant)] if variant != "" and raw.has("variants") else raw.get("solution", []))
	level.apply_level_data(data)
	level.set_physics_process(false)
	_steps(60)
	_dump("start")
	var n: int = 0
	for step: Dictionary in solution:
		var rope: Rope = level.world.ropes[int(step["rope"])]
		var pin: Pin = rope.pin_start if str(step["end"]) == "0" or str(step["end"]) == "start" else rope.pin_end
		level.world.grab(pin)
		for target_v: Variant in step["path"]:
			var target: Vector2 = Vector2(target_v[0], target_v[1])
			var from: Vector2 = pin.drag_target
			var frames: int = int(OS.get_environment("FRAMES")) if OS.get_environment("FRAMES") != "" else 30
			if OS.get_environment("PER") != "":
				frames = clampi(int(from.distance_to(target) / float(OS.get_environment("PER"))), 10, 200)
			for k in frames:
				pin.on_drag(from.lerp(target, float(k + 1) / float(frames)))
				level.step_world(DT)
				if OS.get_environment("DBG") == str(n + 1) and k % 10 == 9:
					print("   dbg tgt ", from.lerp(target, float(k + 1) / float(frames)).round(), " pins ", rope.pin_start.position.round(), rope.pin_end.position.round(), " stretch ", snappedf(level.world.call("_stretch", rope), 0.001))

		_steps(20)
		level._held_touch = 0
		level._drop_held()
		_steps(30)
		for _i in 600:
			if level.world.is_settled():
				break
			level.step_world(DT)
		n += 1
		if OS.get_environment("DUMP") == str(n):
			var ropes_out: Array = []
			for r in level.world.ropes:
				var pts: Array = []
				for pt in r.points:
					pts.append([snappedf(pt.x, 0.1), snappedf(pt.y, 0.1)])
				ropes_out.append({"points": pts, "a": [r.pin_start.position.x, r.pin_start.position.y], "b": [r.pin_end.position.x, r.pin_end.position.y]})
			print("DUMPJSON ", JSON.stringify(ropes_out))
		_dump("step %d rope %d end %s ->" % [n, step["rope"], str(step["end"])])
	_steps(240)
	print("SOLVED ", level.is_solved())
	quit(0)
	return true
