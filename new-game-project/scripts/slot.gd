class_name Slot
extends Node2D
## A coloured slot in the top or bottom row. Accepts any pin; only a pin of the
## same colour counts toward the win.

const RADIUS: float = 34.0
## A released pin touching any part of a free slot locks into it (plus a little grace).
const SNAP_RADIUS: float = RADIUS + Pin.RADIUS + 10.0

var color: Color = Color.WHITE
var is_top: bool = true
var occupant: Pin
## True while a pin of this slot's colour is held and the slot is free: draws a soft halo so the player sees where it can go.
var lit: bool = false:
	set(value):
		if value != lit:
			lit = value
			queue_redraw()


func is_free() -> bool:
	return occupant == null


func _draw() -> void:
	if lit:
		draw_circle(Vector2.ZERO, RADIUS + 14.0, Color(color, 0.28))
	draw_circle(Vector2.ZERO, RADIUS, color.lightened(0.7))
	draw_arc(Vector2.ZERO, RADIUS, 0.0, TAU, 40, color, 5.0, true)
