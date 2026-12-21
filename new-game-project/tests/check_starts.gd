extends SceneTree
## Lists level files whose start board settles into fewer crossings than the file lists (the smoke test's
## "starts tangled" check, for candidate pools). Run: godot --headless --path . -s res://tests/check_starts.gd -- DIR [DIR ...]
## Prints "UNSTABLE <name>" per bad file (name without .json).

var level: Level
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
	var bad: int = 0
	var total: int = 0
	for dir in OS.get_cmdline_user_args():
		for f in DirAccess.get_files_at(dir):
			if not f.ends_with(".json") or not f.begins_with("cand_"):
				continue
			var data: LevelData = LevelData.from_file(dir.path_join(f))
			if not data.is_valid():
				continue
			level.apply_level_data(data)
			for _i in 30:
				level.step_world(1.0 / 60.0)
			total += 1
			if level.world.crossings.size() < data.crossings.size():
				bad += 1
				print("UNSTABLE ", f.get_basename())
	print("CHECKED %d, unstable %d" % [total, bad])
	quit(0)
	return true
