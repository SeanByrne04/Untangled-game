class_name DebugOverlay
extends Node2D
## Debug view of the rope simulation (rope-physics skill): points, constraints,
## crossings with top/bottom markers, plus live stats. Debug builds only.
## Toggle: F3, or a three-finger tap on a phone.

const OK_COLOR: Color = Color(0.1, 0.75, 0.3)
const BAD_COLOR: Color = Color(0.95, 0.1, 0.1)
## Segment error (fraction of rest length) at which a constraint draws fully red.
const BAD_ERROR: float = 0.15

var world: RopeWorld
var level: Level
var enabled: bool = false


func _ready() -> void:
	z_index = RopeRenderer.Z_TOP + 10
	visible = false
	set_process(false)


func toggle() -> void:
	if not OS.is_debug_build():
		return
	enabled = not enabled
	visible = enabled
	set_process(enabled)
	queue_redraw()


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	if world == null:
		return
	var font: Font = ThemeDB.fallback_font
	_draw_constraints_and_points()
	_draw_crossings(font)
	_draw_radii()
	_draw_stats(font)


func _draw_constraints_and_points() -> void:
	for rope in world.ropes:
		for i in rope.segment_count():
			var a: Vector2 = rope.points[i]
			var b: Vector2 = rope.points[i + 1]
			var err: float = absf(a.distance_to(b) - rope.segment_length) / rope.segment_length
			var col: Color = OK_COLOR.lerp(BAD_COLOR, clampf(err / BAD_ERROR, 0.0, 1.0))
			draw_line(a, b, col, 2.0)
		for i in rope.point_count():
			var p: Vector2 = rope.points[i]
			if rope.inv_mass(i) == 0.0:
				draw_circle(p, 6.0, Color.BLACK)
			elif rope.is_lifted(i):
				draw_circle(p, 5.0, Color(1.0, 0.8, 0.0))
			else:
				draw_circle(p, 3.0, Color(0.1, 0.1, 0.1, 0.8))


func _draw_crossings(font: Font) -> void:
	for k in world.crossings.size():
		var c: Crossing = world.crossings[k]
		var p: Vector2 = c.point
		draw_arc(p, 18.0, 0.0, TAU, 24, Color.BLACK, 2.0, true)
		# Top marker: triangle pointing up, in the top rope's colour.
		draw_colored_polygon(PackedVector2Array([p + Vector2(0, -34), p + Vector2(-10, -20), p + Vector2(10, -20)]), c.top.color)
		# Bottom marker: triangle pointing down, in the bottom rope's colour.
		draw_colored_polygon(PackedVector2Array([p + Vector2(0, 34), p + Vector2(-10, 20), p + Vector2(10, 20)]), c.bottom().color)
		var label: String = "#%d T:s%d B:s%d" % [k, c.top_segment(), c.bottom_segment()]
		draw_string(font, p + Vector2(24, 6), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color.BLACK)


func _draw_radii() -> void:
	for pin in world.pins:
		draw_arc(pin.position, Pin.GRAB_RADIUS, 0.0, TAU, 32, Color(0, 0, 0, 0.25), 1.0, true)
	if level != null:
		for slot in level.slots:
			var col: Color = Color(0, 0.6, 0, 0.5) if slot.is_free() else Color(0.6, 0, 0, 0.5)
			draw_arc(slot.position, Slot.SNAP_RADIUS, 0.0, TAU, 32, col, 1.0, true)
	draw_rect(world.bounds, Color(0, 0, 1, 0.4), false, 1.0)


func _draw_stats(font: Font) -> void:
	var lines: PackedStringArray = PackedStringArray()
	lines.append("FPS %d  physics %d Hz" % [Engine.get_frames_per_second(), Engine.physics_ticks_per_second])
	lines.append("crossings %d  under-passes %d  settled %s  max v %.2f" % [world.crossings.size(), world.under_passes.size(), str(world.is_settled()), world.max_point_speed()])
	for k in world.ropes.size():
		var rope: Rope = world.ropes[k]
		lines.append("rope %d: len %.0f  stretch %.3f  pts %d" % [k, rope.rest_length, rope.stretch_ratio(), rope.point_count()])
	var held: String = "none"
	if world.held_pin != null:
		held = "rope %d end" % world.ropes.find(world.held_pin.rope)
	lines.append("held: %s   solved: %s" % [held, str(level.is_solved()) if level != null else "?"])
	var y: float = world.bounds.position.y + 20.0
	draw_rect(Rect2(world.bounds.position.x, world.bounds.position.y, 430, 20.0 * lines.size() + 10.0), Color(1, 1, 1, 0.75))
	for line in lines:
		draw_string(font, Vector2(world.bounds.position.x + 6.0, y), line, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color.BLACK)
		y += 20.0
