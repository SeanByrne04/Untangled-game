class_name WinEffect
extends Node2D
## A short celebration over the win card: confetti falling, or a burst of stars. Frees
## itself when done. Cosmetic only (Look.win_effect).

const DURATION: float = 2.6
const CONFETTI: int = 90
const STARS: int = 14
const PALETTE: Array[Color] = [Color("#e5484d"), Color("#3e7bfa"), Color("#30a46c"), Color("#f5a524"), Color("#8e4ec6"), Color("#e5732a")]

var kind: String = "win_confetti"
var _t: float = 0.0
var _parts: Array[Dictionary] = []


static func spawn(parent: Node, effect: String, width: float, height: float) -> WinEffect:
	var e: WinEffect = WinEffect.new()
	e.kind = effect
	e._start(width, height)
	parent.add_child(e)
	return e


func _start(width: float, height: float) -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.randomize()
	if kind == "win_stars":
		var c: Vector2 = Vector2(width * 0.5, height * 0.42)
		for i in STARS:
			var a: float = TAU * float(i) / float(STARS) + rng.randf_range(-0.15, 0.15)
			_parts.append({"p": c, "v": Vector2.from_angle(a) * rng.randf_range(380.0, 620.0), "c": Color("#f5b301"),
				"r": rng.randf_range(14.0, 26.0), "spin": rng.randf_range(-4.0, 4.0), "a": 0.0})
	else:
		for _i in CONFETTI:
			_parts.append({"p": Vector2(rng.randf_range(0.0, width), rng.randf_range(-height * 0.4, -10.0)),
				"v": Vector2(rng.randf_range(-60.0, 60.0), rng.randf_range(260.0, 520.0)),
				"c": PALETTE[rng.randi_range(0, PALETTE.size() - 1)], "r": rng.randf_range(7.0, 13.0),
				"spin": rng.randf_range(-8.0, 8.0), "a": rng.randf_range(0.0, TAU)})


func _process(delta: float) -> void:
	_t += delta
	if _t >= DURATION:
		queue_free()
		return
	for part in _parts:
		part["p"] += part["v"] * delta
		part["a"] += part["spin"] * delta
		if kind == "win_stars":
			part["v"] *= 0.94
		else:
			part["v"].x += sin(_t * 3.0 + part["spin"]) * 40.0 * delta
	queue_redraw()


func _draw() -> void:
	var fade: float = clampf((DURATION - _t) / 0.6, 0.0, 1.0)
	for part in _parts:
		var col: Color = part["c"]
		col.a = fade
		if kind == "win_stars":
			var pts: PackedVector2Array = StarRow._star(Vector2.ZERO, part["r"], part["r"] * 0.45)
			draw_set_transform(part["p"], part["a"])
			draw_colored_polygon(pts, col)
		else:
			draw_set_transform(part["p"], part["a"])
			draw_rect(Rect2(-part["r"] * 0.5, -part["r"] * 0.3, part["r"], part["r"] * 0.6), col)
	draw_set_transform(Vector2.ZERO)
