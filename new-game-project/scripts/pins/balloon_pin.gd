class_name BalloonPin
extends Pin
## Balloon pin (pin-types skill): the mirror of the weight. While held it behaves like a
## standard pin. Released anywhere but a slot, it floats straight up at a gentle, constant
## speed until it reaches a slot (Level snaps it in), the top edge, or a rope above it,
## pulling its rope up behind it. If its own rope goes taut, it bobs where it is.
## It also floats up from where a level places it.

const RISE_SPEED: float = 150.0
## A balloon held down by a taut rope tries to rise again this often (frames).
const RETRY_FRAMES: int = 20

enum State { RISING, STOPPED, TETHERED }

var state: State = State.RISING
var _retry: int = 0


func on_grab() -> void:
	super()
	state = State.STOPPED


func on_release() -> void:
	super()
	_start_rising()


func on_snapped() -> void:
	state = State.STOPPED


func on_blocked() -> void:
	state = State.TETHERED
	_retry = 0


func is_self_moving() -> bool:
	return state == State.RISING and not held and slot == null


func physics_step(delta: float) -> void:
	if held or slot != null or world == null:
		return
	match state:
		State.TETHERED:
			_retry += 1
			if _retry >= RETRY_FRAMES:
				_start_rising()
		State.STOPPED:
			# Whatever stopped it (a rope above) moved away: rise again.
			if position.y > world.bounds.position.y + RADIUS + 1.0 and world.clearance(self, Vector2.UP, 8.0) > 5.0:
				_start_rising()
	if state != State.RISING:
		return
	var step: float = RISE_SPEED * delta
	var free: float = world.clearance(self, Vector2.UP, step)
	self_target = position + Vector2.UP * free
	if free < step - 0.01:
		state = State.STOPPED


func _start_rising() -> void:
	if slot != null:
		return
	state = State.RISING
	_retry = 0


func _draw() -> void:
	var r: float = RADIUS * (1.2 if held else 1.0)
	if held and z_index >= RopeRenderer.Z_TOP:
		draw_circle(Vector2(6, 12), r, Color(0, 0, 0, 0.2))
	# Light, airy look: pale fill, thin rim, a highlight, and a little knot at the bottom.
	draw_circle(Vector2.ZERO, r, color.darkened(0.2))
	draw_circle(Vector2.ZERO, r - 3.0, color.lightened(0.35))
	draw_circle(Vector2(-r * 0.32, -r * 0.35), r * 0.22, Color(1, 1, 1, 0.75))
	draw_colored_polygon(PackedVector2Array([Vector2(0, r - 6.0), Vector2(-6, r + 4.0), Vector2(6, r + 4.0)]), color.darkened(0.2))
