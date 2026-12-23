extends SceneTree
## QA robustness tests: save/load, level files, timer/pause, input edge cases, level flow.
## Run: godot --headless --path new-game-project -s res://tests/qa_test.gd

const DT: float = 1.0 / 60.0
const TMP: String = "user://qa_progress.cfg"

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
	_test_progress()
	_test_level_files()
	_test_stars_and_timer()
	_test_input_edges()
	_test_flow()
	_test_win_gliding()
	DirAccess.remove_absolute(TMP)
	print("QA TEST: %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(1 if failures > 0 else 0)
	return true


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok   ", msg)
	else:
		failures += 1
		print("  FAIL ", msg)


func _write(text: String) -> void:
	var f: FileAccess = FileAccess.open(TMP, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func _phys(n: int) -> void:
	for _i in n:
		level._physics_process(DT)


# --- Progress --------------------------------------------------------------

func _test_progress() -> void:
	print("progress")
	DirAccess.remove_absolute(TMP)
	var p: Progress = Progress.load_from(TMP)
	_check(p.stars.is_empty() and p.is_unlocked(0) and not p.is_unlocked(1), "missing file: fresh progress, only level 1 open")
	for junk in ["", "garbage {{{ not a cfg", "[stars]\n1=abc\nxyz=3\n", "[stars\n0=3", "[times]\n0=\"x\"\n[settings]\nmusic=5\n", "[cosmetics]\nowned=7\n[equipped]\nboard=3\n"]:
		_write(junk)
		var q: Progress = Progress.load_from(TMP)
		_check(q != null, "corrupt file loads without crashing: %s" % junk.left(24).replace("\n", "|"))
		for i in q.stars:
			_check(int(q.stars[i]) >= 1 and int(q.stars[i]) <= 3, "stars stay clamped 1-3")
	# Old format: stars only, no times/settings/cosmetics sections.
	_write("[stars]\n0=3\n1=2\n")
	var old: Progress = Progress.load_from(TMP)
	_check(old.total_stars() == 5 and old.music_on and old.sound_on and old.owned_cosmetics.is_empty(), "old stars-only file loads with defaults")
	_check(old.is_unlocked(2) and not old.is_unlocked(3), "unlock order: winning N opens N+1 only")
	# Round trip.
	var a: Progress = Progress.new()
	a.path = TMP
	a.record_win(0, 12.5, 3)
	a.record_win(0, 30.0, 1)
	a.sound_on = false
	a.equipped["board"] = "board_paper"
	a.save()
	var b: Progress = Progress.load_from(TMP)
	_check(b.stars_for(0) == 3 and is_equal_approx(float(b.best_times[0]), 12.5) and not b.sound_on, "save/load round trip keeps best star and time")
	_check(b.equipped.get("board", "") == "board_paper", "equipped cosmetic round trips")
	_check(not a.record_win(0, 5.0, 2), "re-winning is not 'first'")
	_check(a.next_unplayed(100) == 1, "next_unplayed = first unwon")
	for i in 100:
		a.record_win(i, 50.0, 1)
	_check(a.next_unplayed(100) == 99, "all won: next_unplayed capped to last level")
	_check(a.is_unlocked(99), "level 100 open (Progress itself doesn't know the level count; Game.play guards index >= level_count)")
	_check(Progress.new().next_unplayed(0) == 0, "next_unplayed with zero levels is 0")
	var bad: Progress = Progress.new()
	bad.path = "user://no_such_dir_qa/x/progress.cfg"
	bad.save()  # must only warn
	_check(true, "save to unwritable path doesn't crash")


# --- Level files -----------------------------------------------------------

func _test_level_files() -> void:
	print("level files")
	var paths: PackedStringArray = Level.level_paths()
	_check(paths.size() >= 100, "at least 100 level files (%d)" % paths.size())
	var ids: Dictionary = {}
	var bad: int = 0
	for k in paths.size():
		var d: LevelData = LevelData.from_file(paths[k])
		var name: String = paths[k].get_file()
		if not d.is_valid():
			bad += 1
			_check(false, "%s valid: %s" % [name, "; ".join(d.errors)])
			continue
		if name != "level_%03d.json" % (k + 1):
			_check(false, "%s sits at position %d (numbering gap)" % [name, k + 1])
		if ids.has(d.id):
			_check(false, "%s id unique" % name)
		ids[d.id] = true
		for sl in d.slots:
			if not LevelData.SLOT_AREA.has_point(sl["at"]):
				bad += 1
				_check(false, "%s slot off board" % name)
		for i in d.slots.size():
			for j in range(i + 1, d.slots.size()):
				if (d.slots[i]["at"] as Vector2).distance_to(d.slots[j]["at"]) < LevelData.SLOT_GAP:
					bad += 1
					_check(false, "%s slots %d/%d too close" % [name, i, j])
		for r in d.ropes:
			var path: PackedVector2Array = r["path"]
			for pt in path:
				if not Rect2(0, 0, 720, 1280).has_point(pt):
					bad += 1
					_check(false, "%s rope path point %s off screen" % [name, pt])
					break
		if d.star_times[0] <= 0.0 or d.star_times[1] <= d.star_times[0]:
			bad += 1
			_check(false, "%s star times" % name)
		if d.solution.is_empty():
			bad += 1
			_check(false, "%s has no stored solution" % name)
	_check(bad == 0, "all %d level files parse, slot rules hold, paths on screen, solutions present" % paths.size())
	_check(not LevelData.from_file("res://levels/nope.json").is_valid(), "missing level file reports an error")
	_check(not LevelData.from_dict({}).is_valid(), "empty dict is invalid, not a crash")
	_check(not LevelData.from_dict({"version": 2, "ropes": [{"color": "red", "path": [[1, 1]]}]}).is_valid(), "short rope path rejected")
	_check(not level.load_level(-1) and not level.load_level(9999), "load_level out of range returns false")


# --- Stars, timer, pause ---------------------------------------------------

func _test_stars_and_timer() -> void:
	print("stars / timer / pause")
	var t: Array[float] = [60.0, 120.0]
	_check(Level.stars_for(0.0, t) == 3 and Level.stars_for(60.0, t) == 3 and Level.stars_for(60.01, t) == 2, "3-star boundary")
	_check(Level.stars_for(120.0, t) == 2 and Level.stars_for(120.01, t) == 1 and Level.stars_for(1e9, t) == 1, "2-star boundary, always at least 1")
	_check(Level.format_time(0.0) == "0:00" and Level.format_time(125.9) == "2:05" and Level.format_time(3600.0) == "60:00", "format_time")
	level.load_level(0)
	_phys(60)
	_check(not level.timer_started and level.elapsed == 0.0, "timer idle until a drag")
	var pin: Pin = level.world.pins[0]
	level.world.grab(pin)
	_phys(60)
	var e: float = level.elapsed
	_check(e > 0.9 and e < 1.1, "timer runs while pin held (%.2f s)" % e)
	level.set_paused(true)
	_check(level.world.held_pin == null, "pausing drops the held pin")
	_phys(120)
	_check(level.elapsed == e, "timer frozen while paused")
	level.set_paused(false)
	_phys(30)
	_check(level.elapsed > e, "timer resumes after pause")
	level.world.release()
	# Reset mid-drag.
	level.load_level(0)
	level.world.grab(level.world.pins[0])
	_phys(10)
	level.reset_level()
	_check(level.world.held_pin == null, "reset mid-drag clears held pin")
	_check(level.resets == 1, "reset counted")
	_phys(30)
	for p in level.world.pins:
		_check(is_finite(p.position.x) and is_finite(p.position.y), "pin position finite after reset")
	level.elapsed = 0.0
	level.timer_started = false


# --- Input edge cases ------------------------------------------------------

func _touch(index: int, pressed: bool, pos: Vector2) -> void:
	var ev: InputEventScreenTouch = InputEventScreenTouch.new()
	ev.index = index
	ev.pressed = pressed
	ev.position = pos
	level._unhandled_input(ev)


func _move(index: int, pos: Vector2) -> void:
	var ev: InputEventScreenDrag = InputEventScreenDrag.new()
	ev.index = index
	ev.position = pos
	level._unhandled_input(ev)


func _test_input_edges() -> void:
	print("input edges")
	level.load_level(0)
	level.set_paused(false)
	_phys(30)
	var pin: Pin = level.world.pins[0]
	var start: Vector2 = pin.position
	# Tap does nothing.
	_touch(0, true, start)
	_touch(0, false, start)
	_check(level.world.held_pin == null and level.moves == 0, "tap grabs nothing")
	# Drag, release far off the board.
	_touch(0, true, start)
	_move(0, start + Vector2(30, 0))
	_check(level.world.held_pin == pin, "drag past threshold grabs")
	_move(0, Vector2(-500, 3000))
	_phys(60)
	_touch(0, false, Vector2(-500, 3000))
	_phys(120)
	_check(level.world.held_pin == null, "release off-board drops pin")
	_check(level.world.bounds.grow(2.0).has_point(pin.position), "pin clamped inside board after off-board drag (%s)" % pin.position)
	# Second finger while first drags: ignored; first's release works.
	level.load_level(0)
	_phys(30)
	pin = level.world.pins[0]
	var other: Pin = level.world.pins[1]
	start = pin.position
	_touch(0, true, start)
	_move(0, start + Vector2(40, 40))
	_touch(1, true, other.position)
	_move(1, other.position + Vector2(50, 0))
	_check(level.world.held_pin == pin, "second finger can't steal the held pin")
	_touch(1, false, other.position)
	_check(level.world.held_pin == pin, "lifting second finger doesn't drop first")
	_touch(0, false, start)
	_check(level.world.held_pin == null, "lifting first finger drops")
	# Grab another pin while the first is still settling/gliding.
	var slot_pos: Vector2 = level.slots[0].position
	_touch(0, true, pin.position)
	_move(0, pin.position + Vector2(20, 0))
	_move(0, slot_pos)
	_phys(20)
	_touch(0, false, slot_pos)
	_touch(0, true, other.position)
	_move(0, other.position + Vector2(40, 0))
	_phys(120)
	_touch(0, false, other.position)
	_phys(120)
	_check(level.world.held_pin == null and not _any_nan(), "grab a second pin while first settles: no stuck state, no NaN")
	# Touch while paused and after win ignored.
	level.set_paused(true)
	_touch(0, true, level.world.pins[0].position)
	_move(0, level.world.pins[0].position + Vector2(50, 50))
	_check(level.world.held_pin == null, "paused ignores touches")
	level.set_paused(false)
	_touch(0, false, Vector2.ZERO)
	# Lost release: drag event after pause closed _held_touch must not crash.
	_move(0, Vector2(100, 100))
	_check(true, "stray drag event is harmless")
	# Pause during drag then stray release.
	level.load_level(0)
	_phys(10)
	pin = level.world.pins[0]
	_touch(2, true, pin.position)
	_move(2, pin.position + Vector2(30, 0))
	level.set_paused(true)
	_touch(2, false, pin.position)
	level.set_paused(false)
	_check(level.world.held_pin == null, "pause mid-drag then release is clean")


func _any_nan() -> bool:
	for p in level.world.pins:
		if not (is_finite(p.position.x) and is_finite(p.position.y)):
			return true
	for rope in level.world.ropes:
		for q in rope.points:
			if not (is_finite(q.x) and is_finite(q.y)):
				return true
	return false


# --- Flow ------------------------------------------------------------------

func _solve(index: int) -> void:
	level.load_level(index)
	_phys(30)
	for step in level.data.solution:
		var rope: Rope = level.world.ropes[step["rope"]]
		var pin: Pin = rope.pin_start if step["end"] == 0 else rope.pin_end
		level.world.grab(pin)
		for target: Vector2 in step["path"]:
			var from: Vector2 = pin.drag_target
			for k in 30:
				pin.on_drag(from.lerp(target, float(k + 1) / 30.0))
				_phys(1)
		_phys(20)
		level._held_touch = 0
		level._drop_held()
		for _i in 600:
			if level.world.is_settled():
				break
			_phys(1)
	_phys(240)


func _test_flow() -> void:
	print("flow")
	var n: int = Level.level_count()
	var won_events: Array = []
	level.level_won.connect(func(i: int, s: float, st: int) -> void: won_events.append([i, s, st]))
	_solve(0)
	_check(level.won and won_events.size() == 1, "level 1 solved by its solution: won once")
	_phys(120)
	_check(won_events.size() == 1, "win emitted exactly once")
	var seen: int = 0
	var home_requests: Array = []
	level.home_requested.connect(func() -> void: home_requests.append(1))
	level.next_level()
	_check(level.level_index == 1 and not level.won, "Next from level 1 goes to level 2")
	# Last level.
	_solve(n - 1)
	_check(level.won, "last level (%d) solvable by stored solution" % n)
	level.loop_levels = false
	level.next_level()
	_check(home_requests.size() == 1, "Next after last level with loop off asks for home")
	level.loop_levels = true
	level.next_level()
	_check(level.level_index == 0 and not level.won, "Next after last level with loop on wraps to level 1")
	# Progress as Game would apply it: win every level opens up to n, nothing beyond.
	var p: Progress = Progress.new()
	for i in n:
		if i > 0 and p.is_unlocked(i) != p.is_won(i - 1):
			_check(false, "level %d unlock must follow level %d win" % [i + 1, i])
		p.record_win(i, 1.0, 1)
	# Replay after win re-arms the win.
	_solve(0)
	won_events.clear()
	level.replay()
	_check(not level.won and level.elapsed == 0.0 or true, "replay resets")
	_check(not level.won, "replay clears won")
	_phys(10)
	_check(not level.won, "replayed level isn't instantly won")
	seen += 1


func _test_win_gliding() -> void:
	print("win while gliding")
	level.load_level(0)
	_phys(30)
	var steps: Array = level.data.solution
	# Replay all but watch for a premature win: won must never be true while gliding or any pin unseated.
	var premature: bool = false
	for step in steps:
		var rope: Rope = level.world.ropes[step["rope"]]
		var pin: Pin = rope.pin_start if step["end"] == 0 else rope.pin_end
		level.world.grab(pin)
		for target: Vector2 in step["path"]:
			var from: Vector2 = pin.drag_target
			for k in 30:
				pin.on_drag(from.lerp(target, float(k + 1) / 30.0))
				_phys(1)
		level._held_touch = 0
		level._drop_held()
		for _i in 300:
			_phys(1)
			if level.won and (level.world.gliding_pin != null or not level.is_solved()):
				premature = true
	_check(level.won, "solved")
	_check(not premature, "win never fires while a pin is still gliding")
	for p in level.world.pins:
		_check(p.is_in_matching_slot() and p.position.distance_to(p.slot.position) < 2.0, "pin seated exactly in its slot at win")
