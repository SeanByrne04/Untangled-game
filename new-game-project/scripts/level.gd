class_name Level
extends Node2D
## Phase 1 prototype level: two ropes, four standard pins, top and bottom slot rows.
## Handles touch input, slot snapping, move count, Reset and the win check.
## Layout (portrait 720x1280): HUD strip, top slots, play area, bottom slots,
## and an empty strip at the bottom reserved for the banner (never covered by play).

const VIEW_SIZE: Vector2 = Vector2(720, 1280)
const HUD_HEIGHT: float = 90.0
const BANNER_RESERVE: float = 110.0
const TOP_SLOT_Y: float = 160.0
const BOTTOM_SLOT_Y: float = 1060.0
const SLOT_XS: Array[float] = [135.0, 285.0, 435.0, 585.0]
## Target rope segment length (px). Short segments keep ropes smooth (rope-physics skill).
const SEGMENT_LENGTH: float = 10.0
const ROPE_THICKNESS: float = 20.0
## A rope is just long enough to reach from a top slot to a bottom slot of its colour
## (the shortest such pair), times this for a little slack.
const ROPE_SLACK: float = 1.05
## Slot colours, left to right. In the solved board the ropes run side by side:
## blue, red, green.
const TOP_COLORS: Array[Color] = [BLUE, RED, GREEN, RED]
const BOTTOM_COLORS: Array[Color] = [BLUE, BLUE, RED, GREEN]
## Level 1 star times (seconds): 3 stars at or under the first, 2 at or under the second,
## otherwise 1. Phase 2 moves these into each level's file.
const STAR_TIMES: Array[float] = [60.0, 120.0]
## A touch only grabs a pin after the finger travels this far (px). Taps do nothing.
const DRAG_THRESHOLD: float = 10.0

const RED: Color = Color("#e5484d")
const BLUE: Color = Color("#3e7bfa")
const GREEN: Color = Color("#30a46c")
const BOARD: Color = Color("#f6f5f2")

var world: RopeWorld
var overlay: DebugOverlay
var slots: Array[Slot] = []
## Count-up timer (seconds). Starts on the first real drag, stops on the win. It never
## fails a level; it only decides the optional stars.
var elapsed: float = 0.0
var timer_started: bool = false
var won: bool = false

var _slot_layer: Node2D
var _specs: Array[Dictionary] = []
var _stress: bool = false
var _held_touch: int = -1
## Pin under the finger that hasn't passed the drag threshold yet.
var _pending_pin: Pin
var _pending_start: Vector2 = Vector2.ZERO
var _active_touches: Dictionary = {}
var _timer_label: Label
var _stars: StarRow
var _win_label: Label


func _ready() -> void:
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
	_build_slots()
	build_level()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, VIEW_SIZE), BOARD)
	# Banner reserve (empty in Phase 1) so the play area is laid out as it will ship.
	draw_rect(Rect2(0.0, VIEW_SIZE.y - BANNER_RESERVE, VIEW_SIZE.x, BANNER_RESERVE), Color(0, 0, 0, 0.04))


func _build_slots() -> void:
	for k in SLOT_XS.size():
		_add_slot(Vector2(SLOT_XS[k], TOP_SLOT_Y), TOP_COLORS[k], true)
		_add_slot(Vector2(SLOT_XS[k], BOTTOM_SLOT_Y), BOTTOM_COLORS[k], false)


func _add_slot(pos: Vector2, color: Color, is_top: bool) -> void:
	var slot: Slot = Slot.new()
	slot.position = pos
	slot.color = color
	slot.is_top = is_top
	_slot_layer.add_child(slot)
	slots.append(slot)


## The starting tangle. Red is a U; blue zig-zags through it, so they cross twice:
## red on top at the upper crossing, blue on top at the lower one. Green zig-zags down the
## right side and its end dips into red's U, lying over red's right side. Each rope is scaled to top_to_bottom_length() of its colour.
static func default_specs() -> Array[Dictionary]:
	return [
		{
			"color": RED,
			"path": PackedVector2Array([Vector2(170, 470), Vector2(560, 470), Vector2(560, 800), Vector2(170, 800)]),
			"length": top_to_bottom_length(RED),
			# First half sits above blue, second half below.
			"height": 2.0, "height_from": 0.5, "height_after": 0.0,
		},
		{
			"color": BLUE,
			"path": PackedVector2Array([Vector2(290, 330), Vector2(450, 590), Vector2(280, 720), Vector2(450, 910), Vector2(330, 990)]),
			"length": top_to_bottom_length(BLUE),
			"height": 1.0,
		},
		{
			"color": GREEN,
			"path": PackedVector2Array([Vector2(500, 720), Vector2(640, 690), Vector2(700, 580), Vector2(570, 480), Vector2(700, 380), Vector2(570, 280), Vector2(690, 210)]),
			"length": top_to_bottom_length(GREEN),
			"height": 3.0,
		},
	]


## Shortest distance from a top slot to a bottom slot of `color`, times ROPE_SLACK.
static func top_to_bottom_length(color: Color) -> float:
	var best: float = INF
	for i in SLOT_XS.size():
		if TOP_COLORS[i] != color:
			continue
		for j in SLOT_XS.size():
			if BOTTOM_COLORS[j] == color:
				best = minf(best, Vector2(SLOT_XS[i], TOP_SLOT_Y).distance_to(Vector2(SLOT_XS[j], BOTTOM_SLOT_Y)))
	return best * ROPE_SLACK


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
	build_from_specs(stress_specs() if _stress else default_specs())


## (Re)builds the current layout (Reset).
func build_level() -> void:
	if _specs.is_empty():
		_specs = default_specs()
	build_from_specs(_specs)


## Lays out ropes from specs: {color, path, length?, height?, height_from?, height_after?}.
## Rope length = path length, or `length` with the path scaled to fit. Heights only decide the starting over/under at each
## crossing; after that the crossing list is the truth.
func build_from_specs(specs: Array[Dictionary]) -> void:
	_specs = specs
	world.clear()
	for slot in slots:
		slot.occupant = null
	elapsed = 0.0
	timer_started = false
	won = false
	_held_touch = -1
	_pending_pin = null
	for k in specs.size():
		var spec: Dictionary = specs[k]
		var path: PackedVector2Array = spec["path"]
		if spec.has("length"):
			path = fit_path(path, spec["length"])
		var rope: Rope = Rope.along_path(spec["color"], path, SEGMENT_LENGTH, ROPE_THICKNESS)
		var h: float = spec.get("height", 1.0)
		var split: float = spec.get("height_from", 2.0)
		var h_after: float = spec.get("height_after", h)
		for i in rope.point_count():
			var t: float = float(i) / float(rope.point_count() - 1)
			rope.heights[i] = h_after if t >= split else h
		rope.base_height = float(k)
		world.add_rope(rope, StandardPin.new(), StandardPin.new())
	world.detect_initial_crossings()
	_update_hud()
	queue_redraw()


func _physics_process(delta: float) -> void:
	world.step(delta)
	if not won and is_solved():
		won = true
		_update_hud()
	tick_timer(delta)


## Advances the timer once the player has started moving pins, until the level is won.
func tick_timer(delta: float) -> void:
	if not timer_started and world.held_pin != null:
		timer_started = true
	if timer_started and not won:
		elapsed += delta
		_update_timer_label()


## Stars for a finish time: 3 at or under STAR_TIMES[0], 2 at or under STAR_TIMES[1],
## otherwise 1. Every win earns at least one star.
static func stars_for(seconds: float) -> int:
	if seconds <= STAR_TIMES[0]:
		return 3
	if seconds <= STAR_TIMES[1]:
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
			if _held_touch < 0 and not won:
				var pin: Pin = _pin_at(touch.position)
				if pin != null:
					# Not grabbed yet: a tap must change nothing.
					_held_touch = touch.index
					_pending_pin = pin
					_pending_start = touch.position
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
			if drag.position.distance_to(_pending_start) < DRAG_THRESHOLD:
				return
			world.grab(_pending_pin)
			_pending_pin = null
		if world.held_pin != null:
			world.held_pin.on_drag(drag.position)
	elif event is InputEventKey:
		var key: InputEventKey = event
		if key.pressed and not key.echo and key.keycode == KEY_F3 and OS.is_debug_build():
			overlay.toggle()
		elif key.pressed and not key.echo and key.keycode == KEY_F4 and OS.is_debug_build():
			toggle_stress_layout()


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
	_try_snap(pin)


func _try_snap(pin: Pin) -> void:
	var best: Slot = null
	var best_d: float = Slot.SNAP_RADIUS
	for slot in slots:
		if not slot.is_free():
			continue
		var d: float = slot.position.distance_to(pin.position)
		if d < best_d:
			best_d = d
			best = slot
	if best != null:
		world.glide_pin(pin, best.position)
		pin.slot = best
		best.occupant = pin


# --- HUD -------------------------------------------------------------------

func _build_hud() -> void:
	var layer: CanvasLayer = CanvasLayer.new()
	add_child(layer)
	_timer_label = Label.new()
	_timer_label.position = Vector2(24, 18)
	_timer_label.add_theme_font_size_override("font_size", 36)
	_timer_label.add_theme_color_override("font_color", Color("#333333"))
	layer.add_child(_timer_label)

	var reset: Button = Button.new()
	reset.text = "Reset"
	reset.position = Vector2(VIEW_SIZE.x - 164, 14)
	reset.size = Vector2(140, 62)
	reset.add_theme_font_size_override("font_size", 28)
	reset.focus_mode = Control.FOCUS_NONE
	reset.pressed.connect(build_level)
	layer.add_child(reset)

	_win_label = Label.new()
	_win_label.position = Vector2(0, 580)
	_win_label.size = Vector2(VIEW_SIZE.x, 80)
	_win_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_win_label.add_theme_font_size_override("font_size", 52)
	_win_label.add_theme_color_override("font_color", Color("#222222"))
	_win_label.add_theme_color_override("font_outline_color", Color.WHITE)
	_win_label.add_theme_constant_override("outline_size", 12)
	layer.add_child(_win_label)

	_stars = StarRow.new()
	_stars.position = Vector2(0, 670)
	_stars.size = Vector2(VIEW_SIZE.x, 90)
	_stars.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_stars)


func _update_timer_label() -> void:
	_timer_label.text = format_time(elapsed)


func _update_hud() -> void:
	_update_timer_label()
	_win_label.text = "Solved in %s!" % format_time(elapsed) if won else ""
	_win_label.visible = won
	_stars.earned = stars_for(elapsed) if won else 0
	_stars.visible = won
