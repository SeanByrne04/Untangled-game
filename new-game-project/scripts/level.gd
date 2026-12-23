class_name Level
extends Node2D
## The play screen. Loads a level file (levels/level_NNN.json, see docs/levels.md) and
## handles touch input, slot snapping, the timer, Reset and the win check.
## Layout (portrait 720x1280): HUD strip, top slots, play area, bottom slots,
## and an empty strip at the bottom reserved for the banner (never covered by play).

const VIEW_SIZE: Vector2 = Vector2(720, 1280)
const HUD_HEIGHT: float = 90.0
const BANNER_RESERVE: float = 110.0
const TOP_SLOT_Y: float = 160.0
const BOTTOM_SLOT_Y: float = 1060.0
## Slot spacing (px) when a row has 4 or fewer slots; rows are centred on the board.
const SLOT_SPACING: float = 150.0
const SLOT_MARGIN: float = 60.0
const LEVELS_DIR: String = "res://levels/"
## Target rope segment length (px). Short segments keep ropes smooth (rope-physics skill).
const SEGMENT_LENGTH: float = 10.0
const ROPE_THICKNESS: float = 20.0
## Elastic ropes are drawn (and collide) a little thinner.
const ELASTIC_THICKNESS: float = 16.0
## Slack on top of a rope's length: a level file's `auto` length is the two slots of the
## rope's colour furthest apart times this; authored levels use the solved route times this.
const ROPE_SLACK: float = 1.02
## An elastic rope's solved route is this many times its rest length (max stretch is 1.5), so it has no spare slack.
const ELASTIC_FIT: float = 1.35
## Star times (seconds) for layouts that aren't loaded from a file (tests, stress layout).
const DEFAULT_STAR_TIMES: Array[float] = [60.0, 120.0]
## A touch only grabs a pin after the finger travels this far (px). Taps do nothing.
const DRAG_THRESHOLD: float = 10.0

## Emitted once when a level loaded from a file is won.
signal level_won(index: int, seconds: float, stars: int)
## Pause menu "Levels", or Next after the last level when loop_levels is off.
signal home_requested
## The player left the win card (Replay, Next or Levels) - when an ad may show.
signal win_dismissed

const RED: Color = Color("#e5484d")
const BLUE: Color = Color("#3e7bfa")
const GREEN: Color = Color("#30a46c")
const BOARD: Color = Color("#f6f5f2")

var world: RopeWorld
var overlay: DebugOverlay
var slots: Array[Slot] = []
## Index into level_paths() of the level being played, and its data (null for a layout
## built straight from specs).
var level_index: int = 0
var data: LevelData
## [3-star, 2-star] finish times of the current level.
var star_times: Array[float] = DEFAULT_STAR_TIMES.duplicate()
## Count-up timer (seconds). Starts on the first real drag, stops on the win. It never
## fails a level; it only decides the optional stars.
var elapsed: float = 0.0
var timer_started: bool = false
var won: bool = false
## Pause menu open: the board and timer stop and touches are ignored.
var paused: bool = false
## On phones taller than 720x1280 the board is moved down by half the extra height
## (centred between the HUD and the banner strip, which stays at the very bottom).
var board_offset: float = 0.0
## Next after the last level goes back to level 1 (true) or asks for the home screen.
var loop_levels: bool = true
## This attempt's drags (pins grabbed) and resets, for the debug playtest log.
var moves: int = 0
var resets: int = 0

var _slot_layer: Node2D
var _specs: Array[Dictionary] = []
var _crossing_tops: Array[Dictionary] = []
var _anchors: PackedVector2Array = PackedVector2Array()
var _level_label: Label
var _caption_label: Label
var _stress: bool = false
var _held_touch: int = -1
## Pin under the finger that hasn't passed the drag threshold yet.
var _pending_pin: Pin
var _pending_start: Vector2 = Vector2.ZERO
var _active_touches: Dictionary = {}
var _timer_label: Label
var _complete: LevelCompletePanel
var _pause: PausePanel
var _hud: CanvasLayer


func _ready() -> void:
	board_offset = maxf(get_viewport_rect().size.y - VIEW_SIZE.y, 0.0) * 0.5
	position.y = board_offset
	_slot_layer = Node2D.new()
	add_child(_slot_layer)
	world = RopeWorld.new()
	world.bounds = Rect2(16.0, HUD_HEIGHT, VIEW_SIZE.x - 32.0, VIEW_SIZE.y - HUD_HEIGHT - BANNER_RESERVE)
	add_child(world)
	overlay = DebugOverlay.new()
	overlay.world = world
	overlay.level = self
	add_child(overlay)
	_build_hud()
	if OS.is_debug_build():
		var editor: DevEditor = DevEditor.new()
		editor.level = self
		add_child(editor)
		var dev: DevTools = DevTools.new()
		dev.level = self
		dev.editor = editor
		_hud.add_child(dev)
	load_level(0)
	world.ghosted.connect(func(_rope: Rope) -> void: Sfx.play("drop"))


func _draw() -> void:
	var screen_h: float = VIEW_SIZE.y + board_offset * 2.0
	draw_rect(Rect2(0.0, -board_offset, VIEW_SIZE.x, screen_h), Look.board)
	if Look.paper_grain:
		# Paper board: faint fixed speckles.
		var rng: RandomNumberGenerator = RandomNumberGenerator.new()
		rng.seed = 7
		for _i in 700:
			var p: Vector2 = Vector2(rng.randf_range(0.0, VIEW_SIZE.x), rng.randf_range(-board_offset, screen_h - board_offset))
			draw_circle(p, rng.randf_range(0.8, 2.2), Look.board.darkened(rng.randf_range(0.04, 0.1)))
	# Banner reserve (empty until Phase 7) at the very bottom of the screen.
	draw_rect(Rect2(0.0, screen_h - board_offset - BANNER_RESERVE, VIEW_SIZE.x, BANNER_RESERVE), Color(0, 0, 0, 0.04))


## Replaces the board's slots. Each: {color: Color, at: Vector2}.
func build_slots(slot_list: Array[Dictionary]) -> void:
	for slot in slots:
		slot.queue_free()
	slots.clear()
	for sl in slot_list:
		_add_slot(sl["at"], sl["color"], (sl["at"] as Vector2).y < VIEW_SIZE.y * 0.5)


func _add_slot(pos: Vector2, color: Color, is_top: bool) -> void:
	var slot: Slot = Slot.new()
	slot.position = pos
	slot.color = color
	slot.is_top = is_top
	_slot_layer.add_child(slot)
	slots.append(slot)


## X positions of `n` slots in a row, centred, SLOT_SPACING apart (closer if they don't fit).
static func slot_xs(n: int) -> Array[float]:
	var xs: Array[float] = []
	if n <= 0:
		return xs
	var spacing: float = SLOT_SPACING if n <= 1 else minf(SLOT_SPACING, (VIEW_SIZE.x - 2.0 * SLOT_MARGIN) / float(n - 1))
	var left: float = VIEW_SIZE.x * 0.5 - spacing * float(n - 1) * 0.5
	for k in n:
		xs.append(left + spacing * float(k))
	return xs


## `path` scaled about its centre so its length is `length`.
static func fit_path(path: PackedVector2Array, length: float) -> PackedVector2Array:
	var total: float = 0.0
	var centre: Vector2 = Vector2.ZERO
	for i in path.size():
		centre += path[i]
		if i > 0:
			total += path[i - 1].distance_to(path[i])
	centre /= float(path.size())
	var out: PackedVector2Array = PackedVector2Array()
	for point in path:
		out.append(centre + (point - centre) * (length / total))
	return out


# --- Level files -----------------------------------------------------------

## Level-complete screen: Replay restarts this level (Reset).
func replay() -> void:
	if won:
		win_dismissed.emit()
	build_level()


## Level-complete screen: Next goes to the next level file; after the last, back to level 1
## (or the home screen when loop_levels is off).
func next_level() -> void:
	if won:
		win_dismissed.emit()
	var next: int = level_index + 1 if data != null else level_index
	if next >= level_count():
		if not loop_levels:
			home_requested.emit()
			return
		next = 0
	load_level(next)


## Level files in play order (file-name order).
static func level_paths() -> PackedStringArray:
	var paths: PackedStringArray = PackedStringArray()
	for file in DirAccess.get_files_at(LEVELS_DIR):
		if file.begins_with("level_") and file.ends_with(".json"):
			paths.append(LEVELS_DIR + file)
	paths.sort()
	return paths


static func level_count() -> int:
	return level_paths().size()


static func make_pin(type: String) -> Pin:
	match type:
		"weight":
			return WeightPin.new()
		"balloon":
			return BalloonPin.new()
		"sticky":
			return StickyPin.new()
		"mirror":
			return MirrorPin.new()
		"fixed":
			return FixedPin.new()
		_:
			return StandardPin.new()


## Loads and lays out level `index` (0-based). Returns false (and leaves the board as it
## was) if the file is missing or has errors.
func load_level(index: int) -> bool:
	var paths: PackedStringArray = level_paths()
	if index < 0 or index >= paths.size():
		push_error("no level %d (%d level files)" % [index, paths.size()])
		return false
	var loaded: LevelData = LevelData.from_file(paths[index])
	if not loaded.is_valid():
		push_error("%s: %s" % [paths[index], "; ".join(loaded.errors)])
		return false
	level_index = index
	_stress = false
	moves = 0
	resets = 0
	apply_level_data(loaded)
	return true


## Lays out a parsed level: slots, ropes, starting crossings and star times.
func apply_level_data(level_data: LevelData) -> void:
	var slot_list: Array[Dictionary] = []
	for sl in level_data.slots:
		slot_list.append({"color": LevelData.COLORS[sl["color"]], "at": sl["at"]})
	build_slots(slot_list)
	var specs: Array[Dictionary] = []
	for r in level_data.ropes:
		var color: Color = LevelData.COLORS[r["color"]]
		var length: float = r["length"]
		var path: PackedVector2Array = r["path"]
		specs.append({
			# An elastic rope's own points may be laid relaxed or stretched by ELASTIC_FIT.
			"exact": length > 0.0 and (path.size() == roundi(length / SEGMENT_LENGTH) + 1
					or (r["type"] == "elastic" and path.size() == roundi(length * ELASTIC_FIT / SEGMENT_LENGTH) + 1)),
			"color": color,
			"path": r["path"],
			"length": level_data.rope_auto_length(r, ROPE_SLACK) if length <= 0.0 else length,
			"pins": r["pins"],
			"elastic": r["type"] == "elastic",
			"ghost": r["type"] == "ghost",
			"height": 1.0,
		})
	build_from_specs(specs, level_data.crossings, level_data.anchors)
	data = level_data
	star_times = level_data.star_times.duplicate()
	_level_label.text = "Level %d" % (level_index + 1)
	_caption_label.text = level_data.caption
	_caption_label.visible = true


## Debug stress layout (performance check, roadmap 1.6): three wavy horizontal ropes woven
## with three wavy vertical ropes - 6 ropes, 9 crossings. `span` is each rope's straight
## length in px: 270 gives ~30 points per rope (the rope-physics target), 600 gives ~65.
static func stress_specs(span: float = 270.0) -> Array[Dictionary]:
	var colors: Array[Color] = [RED, BLUE, GREEN, Color("#f5a524"), Color("#8e4ec6"), Color("#e5732a")]
	var specs: Array[Dictionary] = []
	var gap: float = span / 3.0
	var centre: Vector2 = Vector2(360.0, 640.0)
	for k in 3:
		var path: PackedVector2Array = PackedVector2Array()
		for s in 7:
			path.append(centre + Vector2(-span * 0.5 + span / 6.0 * s, (k - 1) * gap + (12.0 if s % 2 == 0 else -12.0)))
		specs.append({"color": colors[k], "path": path, "height": 1.0 + float(k % 2)})
	for k in 3:
		var path: PackedVector2Array = PackedVector2Array()
		for s in 7:
			path.append(centre + Vector2((k - 1) * gap + (12.0 if s % 2 == 0 else -12.0), -span * 0.5 + span / 6.0 * s))
		specs.append({"color": colors[3 + k], "path": path, "height": 2.0 - float(k % 2)})
	return specs


## Debug: swaps between the normal layout and the 6-rope stress layout.
func toggle_stress_layout() -> void:
	if not OS.is_debug_build():
		return
	_stress = not _stress
	if _stress:
		build_from_specs(stress_specs())
	else:
		load_level(level_index)


## (Re)builds the current layout (Reset).
func build_level() -> void:
	var keep: LevelData = data  # build_from_specs forgets it, which would stop a win after Reset counting
	build_from_specs(_specs, _crossing_tops, _anchors)
	data = keep


## Reset button / pause Restart: logs the abandoned attempt (debug builds) and restarts.
func reset_level() -> void:
	if data != null and not won and timer_started:
		PlaytestLog.write(level_index + 1, "reset", elapsed, moves, resets)
	var keep: int = resets + (0 if won else 1)
	build_level()
	resets = keep


## Leaving the level unfinished (home screen): logs it in debug builds.
func log_leave() -> void:
	if data != null and not won and timer_started:
		PlaytestLog.write(level_index + 1, "left", elapsed, moves, resets)


## Lays out ropes from specs: {color, path, length?, pins?, elastic?, exact?, height?, height_from?, height_after?}.
## Rope length = path length, or `length` with the path scaled to fit. Heights decide the
## starting over/under at each crossing (ties: the later rope is on top), then
## `crossing_tops` ({over, under, at} - rope indices and a point) overrides the crossing of
## those two ropes nearest `at`. After that the crossing list is the truth.
func build_from_specs(specs: Array[Dictionary], crossing_tops: Array[Dictionary] = [],
		anchors: PackedVector2Array = PackedVector2Array()) -> void:
	_anchors = anchors
	_specs = specs
	_crossing_tops = crossing_tops
	data = null
	world.clear()
	for slot in slots:
		slot.occupant = null
	elapsed = 0.0
	timer_started = false
	won = false
	_held_touch = -1
	_pending_pin = null
	if _pause != null:
		paused = false
		_pause.close()
	for k in specs.size():
		var spec: Dictionary = specs[k]
		var path: PackedVector2Array = spec["path"]
		var rope: Rope
		if spec.get("exact", false):
			# The path is the rope's own points (an authored level): use them as they are.
			rope = Rope.new(spec["color"], spec["length"], path.size(), ROPE_THICKNESS)
			for i in path.size():
				rope.points[i] = path[i]
				rope.heights[i] = 0.0
		else:
			# A hand-drawn elastic rope's path is its stretched route; `length` is the rest length.
			var stretched: bool = spec.get("elastic", false) and spec.has("length")
			if spec.has("length"):
				path = fit_path(path, spec["length"] * (ELASTIC_FIT if stretched else 1.0))
				# Scaling is about the centre; a fixed end must stay where the level put it.
				var fixed: int = Array(spec.get("pins", [])).find("fixed")
				if fixed >= 0:
					var end: int = 0 if fixed == 0 else path.size() - 1
					path = Transform2D(0.0, spec["path"][end] - path[end]) * path
			rope = Rope.along_path(spec["color"], path, SEGMENT_LENGTH, ROPE_THICKNESS)
			if spec.get("elastic", false):
				# Laid stretched: the path is the solved route, the rest length is shorter.
				rope.rest_length /= ELASTIC_FIT
				rope.segment_length /= ELASTIC_FIT
		var h: float = spec.get("height", 1.0)
		var split: float = spec.get("height_from", 2.0)
		var h_after: float = spec.get("height_after", h)
		for i in rope.point_count():
			var t: float = float(i) / float(rope.point_count() - 1)
			rope.heights[i] = h_after if t >= split else h
		rope.base_height = float(k)
		if spec.get("elastic", false):
			rope.elastic = true
			rope.thickness = ELASTIC_THICKNESS
		rope.ghost = spec.get("ghost", false)
		var pins: PackedStringArray = spec.get("pins", PackedStringArray(["standard", "standard"]))
		world.add_rope(rope, make_pin(pins[0]), make_pin(pins[1]))
	for at in anchors:
		var stud: FixedPin = FixedPin.new()
		stud.position = at
		world.add_anchor(stud)
	world.detect_initial_crossings()
	for c in crossing_tops:
		var over: Rope = world.ropes[c["over"]]
		var under: Rope = world.ropes[c["under"]]
		if not world.set_crossing_top(over, under, c["at"]):
			push_warning("no crossing of rope %d and rope %d near %s" % [c["over"], c["under"], c["at"]])
	# A pin a level places on a slot of its colour starts locked in it, like one the player put there.
	for pin in world.pins:
		for slot in slots:
			if pin.slot == null and slot.is_free() and slot.color == pin.color and slot.position.distance_to(pin.position) < 8.0:
				pin.slot = slot
				slot.occupant = pin
	_update_hud()
	queue_redraw()


func _physics_process(delta: float) -> void:
	if paused:
		return
	step_world(delta)
	var held: Pin = world.held_pin
	for slot in slots:
		slot.lit = held != null and slot.is_free() and slot.color == held.color
	if not won and is_solved():
		won = true
		Haptics.buzz(Haptics.WIN_MS)
		Sfx.play("win")
		_update_hud()
		if Look.win_effect != "win_none":
			WinEffect.spawn(_hud, Look.win_effect, VIEW_SIZE.x, VIEW_SIZE.y + board_offset * 2.0)
		if data != null:
			PlaytestLog.write(level_index + 1, "won", elapsed, moves, resets)
			level_won.emit(level_index, elapsed, stars_for(elapsed, star_times))
	tick_timer(delta)


## Opens the pause menu (or closes it with on = false).
func set_paused(on: bool) -> void:
	if on and won:
		return
	if on and world.held_pin != null:
		_drop_held()
	_held_touch = -1
	_pending_pin = null
	paused = on
	if on:
		_pause.open()
	else:
		_pause.close()


## Shows and runs the play screen (on) or hides and stops it (off, e.g. on the home screen).
func set_active(on: bool) -> void:
	visible = on
	_hud.visible = on
	process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED


## Advances the timer once the player has started moving pins, until the level is won.
func tick_timer(delta: float) -> void:
	if not timer_started and world.held_pin != null:
		timer_started = true
		_caption_label.visible = false
	if timer_started and not won:
		elapsed += delta
		_update_timer_label()


## Stars for a finish time: 3 at or under times[0], 2 at or under times[1], otherwise 1.
## Every win earns at least one star.
static func stars_for(seconds: float, times: Array[float]) -> int:
	if seconds <= times[0]:
		return 3
	if seconds <= times[1]:
		return 2
	return 1


static func format_time(seconds: float) -> String:
	var whole: int = int(seconds)
	return "%d:%02d" % [whole / 60, whole % 60]


## Win: every pin in a slot of its colour (top or bottom) and no ropes cross
## (including a slack loop still sliding out under a rope).
## Only checked once the board has settled, so a rope passing through doesn't flicker a win.
func is_solved() -> bool:
	if not world.crossings.is_empty() or not world.under_passes.is_empty():
		return false
	for pin in world.pins:
		if not pin.is_in_matching_slot():
			return false
	return world.is_settled()


# --- Input -----------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var touch: InputEventScreenTouch = event
		if touch.pressed:
			_active_touches[touch.index] = true
			if _active_touches.size() == 3 and OS.is_debug_build():
				overlay.toggle()
			elif _active_touches.size() == 4 and OS.is_debug_build():
				overlay.toggle()  # undo the 3-finger toggle that fired a moment ago
				toggle_stress_layout()
			if _held_touch < 0 and not won and not paused:
				var pin: Pin = _pin_at(_board_pos(touch.position))
				if pin != null:
					# Not grabbed yet: a tap must change nothing.
					_held_touch = touch.index
					_pending_pin = pin
					_pending_start = _board_pos(touch.position)
		else:
			_active_touches.erase(touch.index)
			if touch.index == _held_touch:
				if world.held_pin != null:
					_drop_held()
				else:
					_held_touch = -1
					_pending_pin = null
	elif event is InputEventScreenDrag:
		var drag: InputEventScreenDrag = event
		if drag.index != _held_touch:
			return
		if world.held_pin == null and _pending_pin != null:
			if _board_pos(drag.position).distance_to(_pending_start) < DRAG_THRESHOLD:
				return
			world.grab(_pending_pin)
			_pending_pin = null
			moves += 1
			Sfx.play("grab")
		if world.held_pin != null:
			world.held_pin.on_drag(_board_pos(drag.position))
	elif event is InputEventKey:
		var key: InputEventKey = event
		if key.pressed and not key.echo and key.keycode == KEY_F3 and OS.is_debug_build():
			overlay.toggle()
		elif key.pressed and not key.echo and key.keycode == KEY_F4 and OS.is_debug_build():
			toggle_stress_layout()


## A screen position in board coordinates.
func _board_pos(screen: Vector2) -> Vector2:
	return screen - Vector2(0.0, board_offset)


func _pin_at(pos: Vector2) -> Pin:
	var best: Pin = null
	var best_d: float = Pin.GRAB_RADIUS
	for pin in world.pins:
		if not pin.can_grab():
			continue
		var d: float = pin.position.distance_to(pos)
		if d < best_d:
			best_d = d
			best = pin
	return best


func _drop_held() -> void:
	_held_touch = -1
	var pin: Pin = world.held_pin
	if pin == null:
		return
	world.release()
	if not _try_snap(pin):
		Sfx.play("drop")


## One simulation step as play runs it: the ropes, then any falling/floating pin that
## reached a free slot locks in. Tools and tests step through this too.
func step_world(delta: float) -> void:
	world.step(delta)
	_snap_self_moving()


## A pin moving on its own (falling, floating) locks into a free slot it touches, like a
## dropped pin does.
func _snap_self_moving() -> void:
	for pin in world.pins:
		if pin.is_self_moving() and _try_snap(pin):
			pin.on_snapped()


func _try_snap(pin: Pin) -> bool:
	var best: Slot = null
	var best_d: float = Slot.SNAP_RADIUS
	for slot in slots:
		if not slot.is_free():
			continue
		var d: float = slot.position.distance_to(pin.position)
		if d < best_d:
			best_d = d
			best = slot
	if best == null:
		return false
	world.glide_pin(pin, best.position)
	pin.slot = best
	best.occupant = pin
	Haptics.buzz(Haptics.SNAP_MS)
	Sfx.play("snap")
	return true


# --- HUD -------------------------------------------------------------------

func _build_hud() -> void:
	var layer: CanvasLayer = CanvasLayer.new()
	_hud = layer
	add_child(layer)
	_timer_label = Label.new()
	_timer_label.position = Vector2(24, 20)
	_timer_label.add_theme_font_size_override("font_size", 36)
	_timer_label.add_theme_color_override("font_color", Color("#333333"))
	layer.add_child(_timer_label)

	var reset: Button = UiStyle.button("Reset", Vector2(VIEW_SIZE.x - 280, 2), Vector2(150, UiStyle.MIN_TAP), UiStyle.NEUTRAL, UiStyle.TEXT, 28)
	reset.pressed.connect(reset_level)
	layer.add_child(reset)
	var pause: Button = UiStyle.button("II", Vector2(VIEW_SIZE.x - 120, 2), Vector2(96, UiStyle.MIN_TAP), UiStyle.NEUTRAL, UiStyle.TEXT, 30)
	pause.pressed.connect(set_paused.bind(true))
	layer.add_child(pause)

	_caption_label = Label.new()
	_caption_label.position = Vector2(60, 78)
	_caption_label.size = Vector2(VIEW_SIZE.x - 120, 40)
	_caption_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_caption_label.add_theme_font_size_override("font_size", 26)
	layer.add_child(_caption_label)

	_level_label = Label.new()
	_level_label.position = Vector2(0, 18)
	_level_label.size = Vector2(VIEW_SIZE.x, 50)
	_level_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_level_label.add_theme_font_size_override("font_size", 32)
	_level_label.add_theme_color_override("font_color", Color("#555555"))
	layer.add_child(_level_label)

	_complete = LevelCompletePanel.new()
	layer.add_child(_complete)
	_complete.replay_pressed.connect(replay)
	_complete.next_pressed.connect(next_level)
	_complete.home_pressed.connect(func() -> void:
		win_dismissed.emit()
		home_requested.emit())
	_pause = PausePanel.new()
	layer.add_child(_pause)
	_pause.resume_pressed.connect(set_paused.bind(false))
	_pause.restart_pressed.connect(reset_level)
	_pause.home_pressed.connect(func() -> void: home_requested.emit())


func _update_timer_label() -> void:
	_timer_label.text = format_time(elapsed)
	_timer_label.add_theme_color_override("font_color", Look.text)
	_level_label.add_theme_color_override("font_color", Look.text.lerp(Look.board, 0.25))
	_caption_label.add_theme_color_override("font_color", Look.text.lerp(Look.board, 0.25))


func _update_hud() -> void:
	_update_timer_label()
	if won:
		var last: bool = level_index >= level_count() - 1
		var next_text: String = "Next"
		if last:
			next_text = "Level 1" if loop_levels else "Levels"
		_complete.open(level_index + 1, elapsed, stars_for(elapsed, star_times), next_text)
	else:
		_complete.close()
