class_name Pin
extends Node2D
## Base pin. One sits at each end of a rope. Subclasses override the hooks
## (on_grab / on_drag / on_release / physics_step / can_grab) to change behaviour;
## rope physics never special-cases a pin type.

const RADIUS: float = 26.0
const GRAB_RADIUS: float = 60.0

var color: Color = Color.WHITE
var rope: Rope
var slot: Slot
var held: bool = false
## Where the finger wants the pin. RopeWorld moves the pin toward it, limited by rope reach.
var drag_target: Vector2 = Vector2.ZERO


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


func physics_step(_delta: float) -> void:
	pass


func is_in_matching_slot() -> bool:
	return slot != null and slot.color == color


func _draw() -> void:
	var r: float = RADIUS * (1.2 if held else 1.0)
	# Lifted (passing over ropes): a clear drop shadow. Going under a rope, the renderer
	# draws it below that rope instead, so no shadow is needed to tell the two apart.
	if held and z_index >= RopeRenderer.Z_TOP:
		draw_circle(Vector2(6, 12), r, Color(0, 0, 0, 0.25))
	draw_circle(Vector2.ZERO, r, color.darkened(0.35))
	draw_circle(Vector2.ZERO, r - 5.0, color)
	draw_circle(Vector2.ZERO, r * 0.28, color.darkened(0.35))
