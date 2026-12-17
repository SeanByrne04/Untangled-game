class_name WeightPin
extends Pin
## Weight pin (pin-types skill). While held it behaves like a standard pin. Released
## anywhere but a slot, it falls straight down - accelerating, with a capped speed - until
## it lands on a slot (Level snaps it in), the bottom edge, or a rope beneath it. Resting on
## a rope, its weight pulls that rope down a little (and it rides down with it). Its own rope
## is dragged along by the fall; if that rope goes taut, it hangs where it is.
## It also falls from where a level places it.

const GRAVITY: float = 1800.0
const MAX_FALL_SPEED: float = 540.0
## How hard (px per frame) a resting weight pushes the rope under it down.
const LOAD_PUSH: float = 0.5
## A hanging weight (rope taut) tries to fall again this often (frames).
const RETRY_FRAMES: int = 20
## Frames before a refused swing step is tried again.
const SWING_WAIT: int = 2
const HAPTIC_MS: int = 25

enum State { FALLING, ON_ROPE, LANDED, HANGING }

var state: State = State.FALLING
var _speed: float = 0.0
var _retry: int = 0
var _swinging: bool = false
var _swing_wait: int = 0


func on_grab() -> void:
	super()
	state = State.LANDED
	_speed = 0.0


func on_release() -> void:
	super()
	_start_falling()


func on_snapped() -> void:
	state = State.LANDED
	_speed = 0.0


func on_blocked() -> void:
	# Its own rope is taut: it hangs, and swings from there.
	if _swinging:
		_swinging = false
		_swing_wait = SWING_WAIT
		_speed = 0.0  # try again soon with a small step
		return
	state = State.HANGING
	_speed = 0.0
	_retry = 0


func is_self_moving() -> bool:
	return (state == State.FALLING or _swinging) and not held and slot == null


func physics_step(delta: float) -> void:
	if held or slot != null or world == null:
		return
	match state:
		State.HANGING:
			_swing(delta)
			_retry += 1
			if _retry >= RETRY_FRAMES:
				_start_falling()
		State.ON_ROPE:
			if world.clearance(self, Vector2.DOWN, 8.0) > 5.0:
				_start_falling()  # the rope under it moved away
			else:
				world.press(self, Vector2.DOWN * LOAD_PUSH)
		State.LANDED:
			if position.y < world.bounds.end.y - RADIUS - 1.0 and world.clearance(self, Vector2.DOWN, 3.0) > 1.0:
				_start_falling()
	if state != State.FALLING:
		return
	_speed = minf(_speed + GRAVITY * delta, MAX_FALL_SPEED)
	var step: float = _speed * delta
	var free: float = world.clearance(self, Vector2.DOWN, step)
	self_target = position + Vector2.DOWN * free
	if free < step - 0.01:
		var on_edge: bool = position.y + free >= world.bounds.end.y - RADIUS - 0.5
		state = State.LANDED if on_edge else State.ON_ROPE
		if _speed > 200.0:
			Haptics.buzz(HAPTIC_MS)
		_speed = 0.0


func _swing(delta: float) -> void:
	_swing_wait = maxi(0, _swing_wait - 1)
	var dir: Vector2 = swing_dir(Vector2.DOWN) if _swing_wait == 0 else Vector2.ZERO
	_swinging = dir != Vector2.ZERO
	if not _swinging:
		_speed = 0.0
		return
	_speed = minf(_speed + GRAVITY * delta * dir.length(), MAX_FALL_SPEED)
	var step: float = _speed * delta
	self_target = position + dir.normalized() * world.clearance(self, dir.normalized(), step)


func _start_falling() -> void:
	_swinging = false
	if slot != null:
		return
	state = State.FALLING
	_retry = 0


func _draw() -> void:
	var r: float = RADIUS * (1.2 if held else 1.0)
	if held and z_index >= RopeRenderer.Z_TOP:
		draw_circle(Vector2(6, 12), r, Color(0, 0, 0, 0.3))
	# Heavier look: a thick dark rim and a dark weight shape in the middle.
	draw_circle(Vector2.ZERO, r, color.darkened(0.6))
	draw_circle(Vector2.ZERO, r - 8.0, color.darkened(0.15))
	var w: float = r * 0.42
	draw_colored_polygon(PackedVector2Array([
		Vector2(-w * 0.55, -w * 0.7), Vector2(w * 0.55, -w * 0.7), Vector2(w, w * 0.7), Vector2(-w, w * 0.7)]),
		color.darkened(0.6))
