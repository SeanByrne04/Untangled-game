class_name Pin
extends Node2D
## Base pin. One sits at each end of a rope. Subclasses override the hooks
## (on_grab / on_drag / on_release / physics_step / can_grab, and for pins that move on
## their own: is_self_moving / self_target / on_blocked / on_snapped) to change behaviour;
## rope physics never special-cases a pin type.

const RADIUS: float = 26.0
const GRAB_RADIUS: float = 60.0

var color: Color = Color.WHITE
var rope: Rope
var slot: Slot
var held: bool = false
## Where the finger wants the pin. RopeWorld moves the pin toward it, limited by rope reach.
var drag_target: Vector2 = Vector2.ZERO
## The world this pin lives in (set by RopeWorld.add_rope), for queries like clearance().
var world: RopeWorld
## Where a self-moving pin wants to be this frame. RopeWorld moves it there like a held pin:
## eased, at most RopeWorld.MAX_PIN_STEP per substep, and never further than its rope reaches.
var self_target: Vector2 = Vector2.ZERO


func can_grab() -> bool:
	return true


func on_grab() -> void:
	held = true
	drag_target = position
	if slot != null:
		slot.occupant = null
		slot = null
	queue_redraw()


func on_drag(pos: Vector2) -> void:
	drag_target = pos


func on_release() -> void:
	held = false
	queue_redraw()


## Called once per frame before the rope simulation steps.
func physics_step(_delta: float) -> void:
	pass


## True while the pin moves on its own toward self_target (a falling weight, say). Never
## true while held, gliding into a slot, or sitting in a slot.
func is_self_moving() -> bool:
	return false


## Pendulum motion for a pin pulled toward `gravity` while its own rope is taut: the part of
## gravity across the rope (from a few points in from this end - towards the other pin, or
## towards whatever the rope is wrapped round). ZERO once it hangs straight.
func swing_dir(gravity: Vector2) -> Vector2:
	var rope_end: int = rope.end_index_of(self)
	var inward: int = mini(4, rope.point_count() - 1)
	var along: Vector2 = (rope.points[inward if rope_end == 0 else rope.point_count() - 1 - inward] - position).normalized()
	if along.dot(gravity) > 0.2:
		return Vector2.ZERO  # the rope doesn't hold it back
	var across: Vector2 = gravity - along * along.dot(gravity)
	if across.length() < 0.12:
		return Vector2.ZERO
	# Partly inward too: a taut rope pressed on a fixed pin sits at its stretch limit, and a
	# purely sideways step would be refused.
	return across + along * 0.35


## Its rope was too taut to let the pin reach self_target this substep.
func on_blocked() -> void:
	pass


## Its ghost rope was knocked out of its slots and is about to fall.
func on_dislodged() -> void:
	pass


## Level snapped it into a slot it reached on its own.
func on_snapped() -> void:
	pass


func is_in_matching_slot() -> bool:
	return slot != null and slot.color == color


func _draw() -> void:
	var r: float = RADIUS * (1.2 if held else 1.0)
	# Lifted (passing over ropes): a clear drop shadow. Going under a rope, the renderer
	# draws it below that rope instead, so no shadow is needed to tell the two apart.
	if held and z_index >= RopeRenderer.Z_TOP:
		draw_circle(Vector2(6, 12), r, Color(0, 0, 0, 0.25))
	match Look.pin_skin:
		"pin_ring":
			draw_circle(Vector2.ZERO, r, color.darkened(0.35))
			draw_circle(Vector2.ZERO, r - 4.0, color)
			draw_circle(Vector2.ZERO, r * 0.5, Look.board)
			draw_arc(Vector2.ZERO, r * 0.5, 0.0, TAU, 32, color.darkened(0.35), 3.0, true)
		"pin_gem":
			var pts: PackedVector2Array = PackedVector2Array([Vector2(0, -r), Vector2(r, 0), Vector2(0, r), Vector2(-r, 0)])
			draw_colored_polygon(pts, color.darkened(0.35))
			var inner: PackedVector2Array = PackedVector2Array([Vector2(0, -r + 6), Vector2(r - 6, 0), Vector2(0, r - 6), Vector2(-r + 6, 0)])
			draw_colored_polygon(inner, color)
			draw_colored_polygon(PackedVector2Array([Vector2(0, -r + 6), Vector2(r - 6, 0), Vector2(0, 0)]), color.lightened(0.3))
		_:
			draw_circle(Vector2.ZERO, r, color.darkened(0.35))
			draw_circle(Vector2.ZERO, r - 5.0, color)
			draw_circle(Vector2.ZERO, r * 0.28, color.darkened(0.35))
