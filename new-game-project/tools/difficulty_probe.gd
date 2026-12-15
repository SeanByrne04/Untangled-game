extends SceneTree
## Difficulty probe: prints one PROBE line per level file in --from..--to (default all):
##   PROBE <file number> <ropes> <crossings> <solution steps> <special pins> <special ropes> <greedy rounds> <crossings left> <pins placed>
## A dumb bot plays MAX_ROUNDS rounds (each round it drags every loose pin to the nearest free
## slot of its colour). "greedy rounds" is how many it needed to solve the level, or -1; the last
## two numbers are what it left behind (crossings still on the board, pins in their slots).
## Levels the bot solves in a round or two can be brute forced; the harder ones need thought.
## Run: godot --headless --path new-game-project -s res://tools/difficulty_probe.gd -- --from=1 --to=20

const DT: float = 1.0 / 60.0
const MAX_ROUNDS: int = 5

var level: Level
var done: bool = false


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


func _drag_to(pin: Pin, target: Vector2) -> void:
	level.world.grab(pin)
	var from: Vector2 = pin.drag_target
	for k in 30:
		pin.on_drag(from.lerp(target, float(k + 1) / 30.0))
		level.step_world(DT)
	_steps(20)
	level._held_touch = 0
	level._drop_held()
	_steps(30)
	_settle()


## Rounds the greedy bot needs, or -1.
func _greedy() -> int:
	for round in range(1, MAX_ROUNDS + 1):
		for pin in level.world.pins:
			if pin.is_in_matching_slot():
				continue
			var best: Slot = null
			for slot in level.slots:
				if slot.color != pin.color or _taken(slot, pin):
					continue
				if best == null or slot.position.distance_to(pin.position) < best.position.distance_to(pin.position):
					best = slot
			if best != null:
				_drag_to(pin, best.position)
		_steps(120)
		if level.is_solved():
			return round
	return -1


func _placed() -> int:
	var n: int = 0
	for pin in level.world.pins:
		if pin.is_in_matching_slot():
			n += 1
	return n


func _taken(slot: Slot, except: Pin) -> bool:
	for other in level.world.pins:
		if other != except and other.position.distance_to(slot.position) < Slot.SNAP_RADIUS and other.color == slot.color:
			return true
	return false


func _process(_d: float) -> bool:
	if done:
		return true
	done = true
	level.set_physics_process(false)
	var from: int = 1
	var to: int = 999
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--from="):
			from = int(a.substr(7))
		if a.begins_with("--to="):
			to = int(a.substr(5))
	for number in range(from, to + 1):
		var path: String = "res://levels/level_%03d.json" % number
		if not FileAccess.file_exists(path):
			continue
		var data: LevelData = LevelData.from_file(path)
		level.apply_level_data(data)
		_steps(30)
		var special: int = 0
		var elastic: int = 0
		for r in data.ropes:
			if r["type"] != "normal":
				elastic += 1
			for p in r["pins"]:
				if p != "standard":
					special += 1
		var rounds: int = _greedy()
		print("PROBE %d %d %d %d %d %d %d %d %d" % [number, data.ropes.size(), data.crossings.size(), data.solution.size(), special, elastic, rounds, level.world.crossings.size(), _placed()])
	quit()
	return true
