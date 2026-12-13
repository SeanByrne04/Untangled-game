class_name LevelPath
extends Control
## The home screen's winding level path: level 1 at the bottom, later levels above. Drag
## (or mouse wheel) to scroll; tap an unlocked level to play it. Each world (a run of
## levels between pin milestones) has its own colour band; milestone levels - where a new
## pin type first appears - get a bigger node and the pin's name.

signal level_chosen(index: int)

const STEP: float = 128.0
const MARGIN: float = 150.0
const AMPLITUDE: float = 190.0
const NODE_RADIUS: float = 42.0
const MILESTONE_RADIUS: float = 54.0
const TAP_SLOP: float = 14.0
const FRICTION: float = 0.92
## Levels per world; a world starts at each milestone (level 15, 30, ...).
const WORLD_SIZE: int = 15
const WORLD_COLORS: Array[Color] = [
	Color("#e8f1ff"), Color("#fdeedd"), Color("#e6f6ec"), Color("#f3e9fb"),
	Color("#fff6d6"), Color("#fde7e8"), Color("#e4f4f6")]
const PATH_COLOR: Color = Color("#d9d4c8")
const LOCKED: Color = Color("#c9c5bc")
const DONE: Color = Color("#30a46c")
const CURRENT: Color = Color("#3e7bfa")
## Level number -> name of the pin type it introduces (design.md pin table).
const MILESTONES: Dictionary = {15: "Weight", 30: "Balloon", 45: "Sticky", 60: "Elastic", 75: "?", 90: "?"}

var level_count: int = 0
var progress: Progress
var scroll: float = 0.0

var _velocity: float = 0.0
var _press_pos: Vector2 = Vector2.ZERO
var _last_pos: Vector2 = Vector2.ZERO
var _pressing: bool = false
var _dragged: bool = false


func _init() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP


func setup(count: int, p: Progress) -> void:
	level_count = count
	progress = p
	scroll_to_level(p.next_unplayed(count))
	queue_redraw()


func content_height() -> float:
	return MARGIN * 2.0 + STEP * float(maxi(level_count - 1, 0))


func max_scroll() -> float:
	return maxf(content_height() - size.y, 0.0)


## Level i's centre in this control's coordinates (given the current scroll).
func node_position(i: int) -> Vector2:
	var y_content: float = content_height() - MARGIN - STEP * float(i)
	var x: float = size.x * 0.5 + sin(float(i) * 0.75) * AMPLITUDE
	return Vector2(x, y_content - scroll)


func scroll_to_level(i: int) -> void:
	var y_content: float = content_height() - MARGIN - STEP * float(i)
	scroll = clampf(y_content - size.y * 0.6, 0.0, max_scroll())
	queue_redraw()


func is_milestone(i: int) -> bool:
	return MILESTONES.has(i + 1)


## The level whose node contains `pos`, or -1.
func level_at(pos: Vector2) -> int:
	for i in level_count:
		var r: float = (MILESTONE_RADIUS if is_milestone(i) else NODE_RADIUS) + 8.0
		if node_position(i).distance_to(pos) <= r:
			return i
	return -1


## Taps a level node (as a finger would); emits level_chosen if it is unlocked.
func tap(i: int) -> bool:
	if i < 0 or i >= level_count or not progress.is_unlocked(i):
		return false
	level_chosen.emit(i)
	return true


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_scroll_by(-STEP * 0.5)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_scroll_by(STEP * 0.5)
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_pressing = true
				_dragged = false
				_press_pos = mb.position
				_last_pos = mb.position
				_velocity = 0.0
			elif _pressing:
				_pressing = false
				if not _dragged:
					tap(level_at(mb.position))
		accept_event()
	elif event is InputEventMouseMotion and _pressing:
		var mm: InputEventMouseMotion = event
		if mm.position.distance_to(_press_pos) > TAP_SLOP:
			_dragged = true
		if _dragged:
			var dy: float = mm.position.y - _last_pos.y
			_scroll_by(-dy)
			_velocity = -dy
		_last_pos = mm.position
		accept_event()


func _process(_delta: float) -> void:
	if not _pressing and absf(_velocity) > 0.3:
		_scroll_by(_velocity)
		_velocity *= FRICTION


func _scroll_by(dy: float) -> void:
	var s: float = clampf(scroll + dy, 0.0, max_scroll())
	if s != scroll:
		scroll = s
		queue_redraw()
	else:
		_velocity = 0.0


func _draw() -> void:
	if level_count == 0:
		return
	# World colour bands, from halfway below a world's first level to halfway above its last.
	var worlds: int = (level_count) / WORLD_SIZE + 1
	for w in worlds:
		var first: int = maxi(w * WORLD_SIZE - 1, 0)  # level 15 (index 14) starts world 2
		var last: int = mini((w + 1) * WORLD_SIZE - 2, level_count - 1)
		if first > level_count - 1:
			break
		var bottom: float = size.y if w == 0 else node_position(first).y + STEP * 0.5
		var top: float = 0.0 if last == level_count - 1 else node_position(last).y - STEP * 0.5
		draw_rect(Rect2(0, top, size.x, bottom - top), WORLD_COLORS[w % WORLD_COLORS.size()])
	# The path.
	var pts: PackedVector2Array = PackedVector2Array()
	for i in level_count:
		var p: Vector2 = node_position(i)
		if p.y < -STEP * 2.0 or p.y > size.y + STEP * 2.0:
			if pts.size() > 1:
				draw_polyline(pts, PATH_COLOR, 18.0, true)
			pts.clear()
			continue
		if i > 0 and pts.is_empty():
			pts.append(node_position(i - 1))
		pts.append(p)
	if pts.size() > 1:
		draw_polyline(pts, PATH_COLOR, 18.0, true)
	# Nodes.
	var font: Font = get_theme_default_font()
	var current: int = progress.next_unplayed(level_count) if progress != null else 0
	for i in level_count:
		var c: Vector2 = node_position(i)
		if c.y < -MILESTONE_RADIUS * 2.0 or c.y > size.y + MILESTONE_RADIUS * 2.0:
			continue
		var r: float = MILESTONE_RADIUS if is_milestone(i) else NODE_RADIUS
		var unlocked: bool = progress == null or progress.is_unlocked(i)
		var won: bool = progress != null and progress.is_won(i)
		var fill: Color = LOCKED
		if won:
			fill = DONE
		elif unlocked:
			fill = CURRENT
		if i == current and unlocked and not won:
			draw_circle(c, r + 10.0, CURRENT.lightened(0.6))
		draw_circle(c + Vector2(0, 5), r, Color(0, 0, 0, 0.12))
		draw_circle(c, r, fill)
		if is_milestone(i):
			draw_arc(c, r - 6.0, 0, TAU, 48, Color(1, 1, 1, 0.8), 4.0, true)
		var text: String = str(i + 1)
		var fs: int = 34 if r == NODE_RADIUS else 40
		var tw: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string(font, c + Vector2(-tw * 0.5, fs * 0.35), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs,
			Color.WHITE if unlocked else Color("#8d897f"))
		if won:
			_draw_stars(c + Vector2(0, r + 16.0), progress.stars_for(i))
		if is_milestone(i):
			var name: String = "New: %s" % MILESTONES[i + 1]
			var nw: float = font.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x
			var side: float = -1.0 if c.x > size.x * 0.5 else 1.0
			var at: Vector2 = c + Vector2(side * (r + 18.0) - (nw if side < 0.0 else 0.0), 8.0)
			draw_string(font, at, name, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, UiStyle.TEXT)


func _draw_stars(c: Vector2, n: int) -> void:
	for k in 3:
		var p: Vector2 = c + Vector2((k - 1) * 24.0, 0)
		var pts: PackedVector2Array = StarRow._star(p, 11.0, 5.0)
		draw_colored_polygon(pts, StarRow.FILL if k < n else StarRow.EMPTY)
