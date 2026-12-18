class_name DevEditor
extends Node2D
## Level editor (debug builds only, driven by DevTools). Works on `level.data`: drag slots,
## studs and rope points, add and remove them, flip crossings. After every change it
## re-lays the board, so what you see is what a player gets.
## Mouse: left = use the tool, right = delete the thing under the cursor,
## shift + left (Select tool) = insert a point on the rope under the cursor.

enum Tool { SELECT, SLOT, ANCHOR, ROPE, CROSS }

## Fires after every edit and when the selected rope changes (the panel refreshes).
signal changed

const HANDLE_RADIUS: float = 22.0
## Two crossings of the same two ropes closer than this are the same crossing when re-found.
const SAME_CROSSING: float = 40.0

var level: Level
var active: bool = false
## True while the edited level is being played (the board runs); false while editing (frozen).
var testing: bool = false
var tool: Tool = Tool.SELECT
var color: String = "red"
var selected_rope: int = -1

var _grab: Dictionary = {}
var _rope_start: Vector2 = Vector2.ZERO
var _has_start: bool = false


func _ready() -> void:
	z_index = RopeRenderer.Z_TOP + 20


## Starts editing a private copy of the level on the board.
func enter() -> void:
	if level.data == null:
		return
	level.data = LevelData.from_dict(level.data.to_dict())
	active = true
	testing = false
	selected_rope = -1
	_has_start = false
	level.paused = true
	changed.emit()
	queue_redraw()


func exit() -> void:
	active = false
	testing = false
	level.paused = false
	queue_redraw()


## Plays (true) or freezes (false) the edited level; freezing re-lays it from the edit.
func set_testing(on: bool) -> void:
	testing = on
	if on:
		level.apply_level_data(level.data)
		level.paused = false
	else:
		commit()


## Re-lays the board from the edit: rope lengths follow their paths, crossings are re-found.
func commit() -> void:
	var d: LevelData = level.data
	for r in d.ropes:
		r["length"] = path_length(r["path"]) / (Level.ELASTIC_FIT if r["type"] == "elastic" else 1.0)
	_sync_crossings(d)
	level.apply_level_data(d)
	level.paused = not testing
	changed.emit()
	queue_redraw()


func problems() -> PackedStringArray:
	return LevelData.from_dict(level.data.to_dict()).errors


func set_rope_pin(end: int, type: String) -> void:
	if selected_rope < 0:
		return
	var pins: PackedStringArray = level.data.ropes[selected_rope]["pins"]
	pins[end] = type
	level.data.ropes[selected_rope]["pins"] = pins
	commit()


func set_rope_type(type: String) -> void:
	if selected_rope >= 0:
		level.data.ropes[selected_rope]["type"] = type
		commit()


func simplify_selected() -> void:
	if selected_rope >= 0:
		level.data.ropes[selected_rope]["path"] = simplify(level.data.ropes[selected_rope]["path"], 8.0)
		commit()


func delete_selected() -> void:
	if selected_rope >= 0:
		_remove_rope(selected_rope)
		commit()


# --- Input -----------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if not active or testing:
		return
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		var pos: Vector2 = _board(mb.position)
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_press(pos, mb.shift_pressed)
			else:
				_grab = {}
		elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			_remove_at(pos)
	elif event is InputEventMouseMotion and not _grab.is_empty():
		_move_grab(_board((event as InputEventMouseMotion).position))
	elif event is InputEventKey and (event as InputEventKey).pressed and (event as InputEventKey).keycode == KEY_ESCAPE:
		_has_start = false
		queue_redraw()


func _board(screen: Vector2) -> Vector2:
	return (screen - Vector2(0.0, level.board_offset)).round()


func _press(pos: Vector2, shift: bool) -> void:
	var d: LevelData = level.data
	match tool:
		Tool.SELECT:
			var h: Dictionary = _handle_at(pos)
			if h.is_empty():
				if shift:
					_insert_point(pos)
				return
			if h["kind"] == "rope":
				selected_rope = h["rope"]
			_grab = h
			changed.emit()
			queue_redraw()
		Tool.SLOT:
			d.slots.append({"color": color, "at": pos})
			commit()
		Tool.ANCHOR:
			d.anchors.append(pos)
			commit()
		Tool.ROPE:
			if not _has_start:
				_rope_start = pos
				_has_start = true
				queue_redraw()
			else:
				d.ropes.append({"type": "normal", "color": color, "path": PackedVector2Array([_rope_start, pos]),
					"length": 0.0, "pins": PackedStringArray(["standard", "standard"])})
				selected_rope = d.ropes.size() - 1
				_has_start = false
				commit()
		Tool.CROSS:
			_flip_crossing(pos)


func _handle_at(pos: Vector2) -> Dictionary:
	var d: LevelData = level.data
	var best: Dictionary = {}
	var best_d: float = HANDLE_RADIUS
	for i in d.slots.size():
		var dist: float = (d.slots[i]["at"] as Vector2).distance_to(pos)
		if dist < best_d:
			best_d = dist
			best = {"kind": "slot", "index": i}
	for i in d.anchors.size():
		var dist: float = d.anchors[i].distance_to(pos)
		if dist < best_d:
			best_d = dist
			best = {"kind": "anchor", "index": i}
	for r in d.ropes.size():
		var path: PackedVector2Array = d.ropes[r]["path"]
		for k in path.size():
			var dist: float = path[k].distance_to(pos)
			if dist < best_d:
				best_d = dist
				best = {"kind": "rope", "rope": r, "index": k}
	return best


func _move_grab(pos: Vector2) -> void:
	var d: LevelData = level.data
	match _grab["kind"]:
		"slot":
			d.slots[_grab["index"]]["at"] = pos
		"anchor":
			d.anchors[_grab["index"]] = pos
		"rope":
			var path: PackedVector2Array = d.ropes[_grab["rope"]]["path"]
			path[_grab["index"]] = pos
			d.ropes[_grab["rope"]]["path"] = path
	commit()


func _remove_at(pos: Vector2) -> void:
	var h: Dictionary = _handle_at(pos)
	if h.is_empty():
		return
	var d: LevelData = level.data
	match h["kind"]:
		"slot":
			d.slots.remove_at(h["index"])
		"anchor":
			d.anchors.remove_at(h["index"])
		"rope":
			var path: PackedVector2Array = d.ropes[h["rope"]]["path"]
			if path.size() > 2:
				path.remove_at(h["index"])
				d.ropes[h["rope"]]["path"] = path
			else:
				_remove_rope(h["rope"])
	commit()


func _remove_rope(index: int) -> void:
	level.data.ropes.remove_at(index)
	# Crossings and the solution name ropes by number, so they would point at the wrong ropes.
	level.data.crossings.clear()
	level.data.solution.clear()
	selected_rope = -1


func _insert_point(pos: Vector2) -> void:
	var d: LevelData = level.data
	for r in d.ropes.size():
		var path: PackedVector2Array = d.ropes[r]["path"]
		for k in path.size() - 1:
			if Geometry2D.get_closest_point_to_segment(pos, path[k], path[k + 1]).distance_to(pos) < 14.0:
				path.insert(k + 1, pos)
				d.ropes[r]["path"] = path
				selected_rope = r
				commit()
				return


func _flip_crossing(pos: Vector2) -> void:
	for c in level.data.crossings:
		if (c["at"] as Vector2).distance_to(pos) < 30.0:
			var over: int = c["over"]
			c["over"] = c["under"]
			c["under"] = over
			commit()
			return


# --- Geometry --------------------------------------------------------------

## Re-finds where the ropes' paths cross. A crossing found again near an old one keeps
## which rope was on top; a new one puts the later rope on top.
func _sync_crossings(d: LevelData) -> void:
	var fresh: Array[Dictionary] = []
	for i in d.ropes.size():
		for j in range(i + 1, d.ropes.size()):
			for at in intersections(d.ropes[i]["path"], d.ropes[j]["path"]):
				var over: int = j
				for c in d.crossings:
					if (c["at"] as Vector2).distance_to(at) < SAME_CROSSING and c["over"] + c["under"] == i + j and maxi(c["over"], c["under"]) == j:
						over = c["over"]
						break
				fresh.append({"over": over, "under": i + j - over, "at": at.round()})
	d.crossings = fresh


static func intersections(a: PackedVector2Array, b: PackedVector2Array) -> Array[Vector2]:
	var found: Array[Vector2] = []
	for i in a.size() - 1:
		for j in b.size() - 1:
			var hit: Variant = Geometry2D.segment_intersects_segment(a[i], a[i + 1], b[j], b[j + 1])
			if hit is Vector2 and found.all(func(p: Vector2) -> bool: return p.distance_to(hit) > 6.0):
				found.append(hit)
	return found


static func path_length(path: PackedVector2Array) -> float:
	var total: float = 0.0
	for i in range(1, path.size()):
		total += path[i - 1].distance_to(path[i])
	return total


## Douglas-Peucker: the fewest points that keep the path within `eps` px of the original.
static func simplify(path: PackedVector2Array, eps: float) -> PackedVector2Array:
	if path.size() < 3:
		return path
	var keep: PackedByteArray = PackedByteArray()
	keep.resize(path.size())
	keep[0] = 1
	keep[path.size() - 1] = 1
	var todo: Array[Vector2i] = [Vector2i(0, path.size() - 1)]
	while not todo.is_empty():
		var span: Vector2i = todo.pop_back()
		var far: int = -1
		var far_d: float = eps
		for k in range(span.x + 1, span.y):
			var dist: float = Geometry2D.get_closest_point_to_segment(path[k], path[span.x], path[span.y]).distance_to(path[k])
			if dist > far_d:
				far_d = dist
				far = k
		if far >= 0:
			keep[far] = 1
			todo.append(Vector2i(span.x, far))
			todo.append(Vector2i(far, span.y))
	var out: PackedVector2Array = PackedVector2Array()
	for k in path.size():
		if keep[k] == 1:
			out.append(path[k])
	return out


# --- Drawing ---------------------------------------------------------------

func _draw() -> void:
	if not active or level.data == null:
		return
	var d: LevelData = level.data
	for sl in d.slots:
		draw_arc(sl["at"], 14.0, 0.0, TAU, 20, Color.BLACK, 3.0, true)
	for a in d.anchors:
		draw_arc(a, 14.0, 0.0, TAU, 20, Color.BLACK, 3.0, true)
	for r in d.ropes.size():
		var path: PackedVector2Array = d.ropes[r]["path"]
		var col: Color = LevelData.COLORS[d.ropes[r]["color"]]
		for k in path.size():
			var end: bool = k == 0 or k == path.size() - 1
			var radius: float = (9.0 if end else 5.0) + (2.0 if r == selected_rope else 0.0)
			draw_circle(path[k], radius + 2.0, Color.BLACK)
			draw_circle(path[k], radius, col)
	var font: Font = ThemeDB.fallback_font
	for c in d.crossings:
		var p: Vector2 = c["at"]
		draw_arc(p, 16.0, 0.0, TAU, 20, Color.BLACK, 2.0, true)
		draw_colored_polygon(PackedVector2Array([p + Vector2(0, -34), p + Vector2(-9, -20), p + Vector2(9, -20)]),
			LevelData.COLORS[d.ropes[c["over"]]["color"]])
		draw_string(font, p + Vector2(20, 6), "%d over %d" % [c["over"], c["under"]], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color.BLACK)
	if _has_start:
		draw_circle(_rope_start, 10.0, LevelData.COLORS[color])
