class_name Slot
extends Node2D
## A coloured slot in the top or bottom row. Accepts any pin; only a pin of the
## same colour counts toward the win.

const SNAP_RADIUS: float = 70.0
const RADIUS: float = 34.0

var color: Color = Color.WHITE
var is_top: bool = true
var occupant: Pin


func is_free() -> bool:
	return occupant == null


func _draw() -> void:
	draw_circle(Vector2.ZERO, RADIUS, color.lightened(0.7))
	draw_arc(Vector2.ZERO, RADIUS, 0.0, TAU, 40, color, 5.0, true)
