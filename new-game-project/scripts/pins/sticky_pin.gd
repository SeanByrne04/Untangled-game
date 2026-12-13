class_name StickyPin
extends Pin
## Sticky pin (pin-types skill). Released near another rope (within STICK_RADIUS of it), it
## sticks to the nearest point on that rope - keeping the small gap it had, so it rests
## against the rope instead of cutting into it - and follows it as that rope moves (as far as its
## own rope allows). Grabbing it again detaches it. Released with no other rope in range, it
## behaves like a standard pin.

const STICK_RADIUS: float = 50.0
## A stuck pin within this many px of its spot counts as there (so the board can settle).
const FOLLOW_SLOP: float = 1.5

## The rope and point it is stuck to (null when free).
var stuck_rope: Rope
var stuck_index: int = -1
## Pin position minus the stuck point, kept while stuck.
var stuck_offset: Vector2 = Vector2.ZERO


func on_grab() -> void:
	super()
	_detach()


func on_release() -> void:
	super()
	if world == null or slot != null:
		return
	var hit: Dictionary = world.nearest_rope_point(self, STICK_RADIUS)
	if not hit.is_empty():
		stuck_rope = hit["rope"]
		stuck_index = hit["index"]
		# Rest just clear of the rope, so neither keeps pushing the other.
		var off: Vector2 = position - stuck_rope.points[stuck_index]
		var clear: float = RADIUS + stuck_rope.thickness * 0.5 + 2.0
		stuck_offset = off.normalized() * maxf(off.length(), clear) if off.length() > 0.5 else Vector2.UP * clear
		queue_redraw()


func on_snapped() -> void:
	_detach()


func on_dislodged() -> void:
	_detach()


func is_stuck() -> bool:
	return stuck_rope != null


## Moving only while catching up with the point it is stuck to, so a stuck pin at rest
## doesn't keep the board from settling.
func is_self_moving() -> bool:
	return is_stuck() and not held and slot == null and position.distance_to(stuck_point()) > FOLLOW_SLOP


func physics_step(_delta: float) -> void:
	if is_stuck() and stuck_rope.falling:
		_detach()
	if is_stuck():
		self_target = stuck_point()


## Where a stuck pin belongs: the stuck point plus the gap it stuck with.
func stuck_point() -> Vector2:
	return stuck_rope.points[stuck_index] + stuck_offset


func _detach() -> void:
	stuck_rope = null
	stuck_index = -1
	queue_redraw()


func _draw() -> void:
	var r: float = RADIUS * (1.2 if held else 1.0)
	if held and z_index >= RopeRenderer.Z_TOP:
		draw_circle(Vector2(6, 12), r, Color(0, 0, 0, 0.25))
	draw_circle(Vector2.ZERO, r, color.darkened(0.35))
	draw_circle(Vector2.ZERO, r - 5.0, color)
	# Sticky look: a ring of little dots (filled in white while stuck to a rope).
	for k in 8:
		var p: Vector2 = Vector2.from_angle(TAU * k / 8.0) * (r - 11.0)
		draw_circle(p, 3.2, Color.WHITE if is_stuck() else color.darkened(0.35))
	draw_circle(Vector2.ZERO, r * 0.22, color.darkened(0.35))
