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
const ROPE_POINTS: int = 32
const ROPE_THICKNESS: float = 20.0
## A touch only grabs a pin after the finger travels this far (px). Taps do nothing.
const DRAG_THRESHOLD: float = 10.0

const RED: Color = Color("#e5484d")
const BLUE: Color = Color("#3e7bfa")
const BOARD: Color = Color("#f6f5f2")

var world: RopeWorld
var overlay: DebugOverlay
var slots: Array[Slot] = []
var moves: int = 0
var won: bool = false

var _slot_layer: Node2D
var _held_touch: int = -1
## Pin under the finger that hasn't passed the drag threshold yet.
var _pending_pin: Pin
var _pending_start: Vector2 = Vector2.ZERO
var _active_touches: Dictionary = {}
var _moves_label: Label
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
	var top_colors: Array[Color] = [RED, BLUE, RED, BLUE]
	var bottom_colors: Array[Color] = [BLUE, RED, BLUE, RED]
	for k in SLOT_XS.size():
		_add_slot(Vector2(SLOT_XS[k], TOP_SLOT_Y), top_colors[k], true)
		_add_slot(Vector2(SLOT_XS[k], BOTTOM_SLOT_Y), bottom_colors[k], false)


func _add_slot(pos: Vector2, color: Color, is_top: bool) -> void:
	var slot: Slot = Slot.new()
	slot.position = pos
	slot.color = color
	slot.is_top = is_top
	_slot_layer.add_child(slot)
	slots.append(slot)


## (Re)builds the starting tangle. Red is a U; blue zig-zags through it, so they
## cross twice: red on top at the upper crossing, blue on top at the lower one.
func build_level() -> void:
	world.clear()
	for slot in slots:
		slot.occupant = null
	moves = 0
	won = false
	_held_touch = -1
	_pending_pin = null

	var red_path: PackedVector2Array = PackedVector2Array([
		Vector2(170, 470), Vector2(560, 470), Vector2(560, 800), Vector2(170, 800)])
	var blue_path: PackedVector2Array = PackedVector2Array([
		Vector2(290, 330), Vector2(450, 590), Vector2(280, 720), Vector2(450, 910), Vector2(330, 990)])
	var red: Rope = Rope.along_path(RED, red_path, ROPE_POINTS, ROPE_THICKNESS)
	var blue: Rope = Rope.along_path(BLUE, blue_path, ROPE_POINTS, ROPE_THICKNESS)
	# Heights only decide the starting over/under; after that the crossing list is the truth.
	for i in red.point_count():
		red.heights[i] = 2.0 if i < red.point_count() / 2 else 0.0
		blue.heights[i] = 1.0
	red.base_height = 1.0
	blue.base_height = 2.0
	world.add_rope(red, StandardPin.new(), StandardPin.new())
	world.add_rope(blue, StandardPin.new(), StandardPin.new())
	world.detect_initial_crossings()
	_update_hud()
	queue_redraw()


func _physics_process(delta: float) -> void:
	world.step(delta)
	if not won and is_solved():
		won = true
		_update_hud()


## Win: every pin in a slot of its colour (top or bottom) and no ropes cross.
## Only checked once the board has settled, so a rope passing through doesn't flicker a win.
func is_solved() -> bool:
	if not world.crossings.is_empty():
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
	moves += 1
	_update_hud()


func _try_snap(pin: Pin) -> void:
	var anchor: Vector2 = world.other_pin(pin).position
	var best: Slot = null
	var best_d: float = Slot.SNAP_RADIUS
	for slot in slots:
		if not slot.is_free():
			continue
		# Never snap somewhere the rope can't reach.
		if slot.position.distance_to(anchor) > pin.rope.rest_length:
			continue
		var d: float = slot.position.distance_to(pin.position)
		if d < best_d:
			best_d = d
			best = slot
	if best != null:
		pin.position = best.position
		pin.slot = best
		best.occupant = pin


# --- HUD -------------------------------------------------------------------

func _build_hud() -> void:
	var layer: CanvasLayer = CanvasLayer.new()
	add_child(layer)
	_moves_label = Label.new()
	_moves_label.position = Vector2(24, 22)
	_moves_label.add_theme_font_size_override("font_size", 30)
	_moves_label.add_theme_color_override("font_color", Color("#333333"))
	layer.add_child(_moves_label)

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


func _update_hud() -> void:
	_moves_label.text = "Moves: %d" % moves
	_win_label.text = "Solved in %d moves!" % moves if won else ""
	_win_label.visible = won
