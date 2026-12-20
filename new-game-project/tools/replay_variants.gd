extends SceneTree
## Replays each level's candidate solutions ("variants": a list of solutions) in the real physics, the way
## tests/smoke_test.gd does (30 frames per waypoint), and prints which one wins.
## Run: godot --headless --path new-game-project -s res://tools/replay_variants.gd -- --dir=<res:// or absolute folder> [--shard=i/n]
## Output: RV <file> PASS <variant index>, or RV <file> FAIL.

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


func _drag(pin: Pin, waypoints: Array) -> void:
	level.world.grab(pin)
	for target_v: Variant in waypoints:
		var target: Vector2 = Vector2(target_v[0], target_v[1])
		var start: Vector2 = pin.drag_target
		for k in 30:
			pin.on_drag(start.lerp(target, float(k + 1) / 30.0))
			level.step_world(DT)
	_steps(20)
	level._held_touch = 0
	level._drop_held()
	_steps(30)
	for _i in 600:
		if level.world.is_settled():
			break
		level.step_world(DT)


func _try(data: LevelData, solution: Array) -> bool:
	level.apply_level_data(data)
	level.set_physics_process(false)
	_steps(30)
	for step: Dictionary in solution:
		var rope: Rope = level.world.ropes[int(step["rope"])]
		_drag(rope.pin_start if str(step["end"]) == "start" else rope.pin_end, step["path"])
	_steps(240)
	return level.is_solved()


func _process(_d: float) -> bool:
	if done:
		return true
	done = true
	var dir: String = ""
	var shard: int = 0
	var shards: int = 1
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--dir="):
			dir = a.substr(6)
		elif a.begins_with("--shard="):
			var parts: PackedStringArray = a.substr(8).split("/")
			shard = int(parts[0])
			shards = int(parts[1])
	var names: PackedStringArray = PackedStringArray()
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".json") and f != "proofs.json" and f != "meta.json":
			names.append(f)
	names.sort()
	for k in names.size():
		if k % shards != shard:
			continue
		var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(dir + "/" + names[k]))
		var data: LevelData = LevelData.from_dict(raw)
		if not data.is_valid():
			print("RV ", names[k], " INVALID ", "; ".join(data.errors))
			continue
		var variants: Array = raw.get("variants", [])
		var won: int = -1
		for v in variants.size():
			if _try(data, variants[v]):
				won = v
				break
		if won >= 0:
			print("RV ", names[k], " PASS ", won)
		else:
			print("RV ", names[k], " FAIL")
	quit(0)
	return true
