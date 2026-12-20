extends SceneTree
## Proves designed levels: each stored solution must solve its level, and every shortcut listed
## for it in the proofs file (see tools/gen_designed.py) must leave it unsolved.
## Run: godot --headless --path new-game-project -s res://tools/prove_levels.gd -- --dir=<folder> [--only=name] [--skip=N]
## Prints one line per level: PROVE <name> PASS, or PROVE <name> FAIL <why>.

const DT: float = 1.0 / 60.0

var level: Level
var done: bool = false
## --uniform: drag every waypoint in 30 frames, as the smoke test does, instead of scaling with distance.
var uniform: bool = false


func _initialize() -> void:
	PlaytestLog.path = ""
	level = (load("res://scenes/level.tscn") as PackedScene).instantiate() as Level
	root.add_child(level)


func _steps(n: int) -> void:
	for _i in n:
		level.step_world(DT)


func _settle() -> void:
	for _i in 600:
		if level.world.is_settled():
			return
		level.step_world(DT)


func _drag(pin: Pin, waypoints: Array[Vector2]) -> void:
	level.world.grab(pin)
	for target in waypoints:
		var from: Vector2 = pin.drag_target
		var frames: int = 30 if uniform else clampi(int(from.distance_to(target) / 10.0), 4, 30)
		for k in frames:
			pin.on_drag(from.lerp(target, float(k + 1) / float(frames)))
			level.step_world(DT)
	_steps(20)
	level._held_touch = 0
	level._drop_held()
	_steps(30)
	_settle()


func _points(list: Array) -> Array[Vector2]:
	var out: Array[Vector2] = []
	for p in list:
		out.append(Vector2(p[0], p[1]))
	return out


func _fresh(data: LevelData) -> void:
	level.apply_level_data(data)
	level.set_physics_process(false)
	_steps(60)


func _pin(rope: int, end: Variant) -> Pin:
	var r: Rope = level.world.ropes[rope]
	return r.pin_start if str(end) == "start" or str(end) == "0" else r.pin_end


func _prove(path: String, shortcuts: Array) -> String:
	var data: LevelData = LevelData.from_file(path)
	if not data.is_valid():
		return "FAIL invalid: %s" % "; ".join(data.errors)
	_fresh(data)
	if level.is_solved():
		return "FAIL already solved"
	for step in data.solution:
		_drag(_pin(step["rope"], step["end"]), _step_path(step))
	_steps(240)
	if not level.is_solved():
		return "FAIL solution does not solve it (crossings %d: %s; loose pins: %s)" % [level.world.crossings.size(), _crossing_names(), _loose_pins()]
	for n in shortcuts.size():
		_fresh(data)
		for step in shortcuts[n]:
			_drag(_pin(int(step[0]), step[1]), _points(step[2]))
		_steps(240)
		if level.is_solved():
			return "FAIL shortcut %d solves it" % n
	return "PASS"


func _crossing_names() -> String:
	var names: PackedStringArray = PackedStringArray()
	for c in level.world.crossings:
		names.append("%s/%s" % [c.top.color, c.bottom().color])
	return ",".join(names)


func _loose_pins() -> String:
	var loose: PackedStringArray = PackedStringArray()
	for pin in level.world.pins:
		if not pin.is_in_matching_slot():
			loose.append("%s@%s" % [pin.color, pin.position.round()])
	return ",".join(loose)


func _step_path(step: Dictionary) -> Array[Vector2]:
	var out: Array[Vector2] = []
	for p: Vector2 in step["path"]:
		out.append(p)
	return out


func _process(_d: float) -> bool:
	if done:
		return true
	done = true
	var dir: String = ""
	var only: String = ""
	var skip: int = 0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--dir="):
			dir = a.substr(6)
		elif a.begins_with("--only="):
			only = a.substr(7)
		elif a == "--uniform":
			uniform = true
		elif a.begins_with("--skip="):
			skip = int(a.substr(7))
	var proofs: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(dir + "/proofs.json"))
	var names: PackedStringArray = PackedStringArray()
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".json") and f != "proofs.json" and f != "meta.json":
			names.append(f.get_basename())
	names.sort()
	for k in range(skip, names.size()):
		var name: String = names[k]
		if only != "" and name != only:
			continue
		print("PROVE ", name, " ", _prove(dir + "/" + name + ".json", proofs.get(name, [])))
	quit(0)
	return true
