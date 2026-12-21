class_name LevelData
extends RefCounted
## One level, read from `levels/level_NNN.json`. The format is documented in
## docs/levels.md. Parsing never throws: problems are collected in `errors`, and a level
## with errors must not be played.

const FORMAT_VERSION: int = 2
## Slots must sit inside this part of the board (centres), and at least SLOT_GAP apart.
const SLOT_AREA: Rect2 = Rect2(50.0, 130.0, 620.0, 1000.0)
const SLOT_GAP: float = 72.0
## A fixed pin may sit closer to a slot: close enough that a rope can't pass between it and the pin there.
const ANCHOR_SLOT_GAP: float = 52.0
## Rope / slot colours a level may use, by name.
const COLORS: Dictionary = {
	"red": Color("#e5484d"),
	"blue": Color("#3e7bfa"),
	"green": Color("#30a46c"),
	"yellow": Color("#f5a524"),
	"purple": Color("#8e4ec6"),
	"orange": Color("#e5732a"),
}
## Pin types a level may use (more arrive in Phase 3).
const PIN_TYPES: PackedStringArray = ["standard", "weight", "balloon", "sticky", "fixed", "mirror"]

var id: String = ""
var seed: int = 0
var hand_edited: bool = false
var generator: String = ""
var difficulty: int = 0
## [3-star time, 2-star time] in seconds, ascending.
## Optional one-line hint shown until the first drag (new pin types).
var caption: String = ""
var star_times: Array[float] = []
## Each: {color: String, at: Vector2} - anywhere on the board.
var slots: Array[Dictionary] = []
## Fixed studs (FixedPin) ropes wrap around.
var anchors: PackedVector2Array = PackedVector2Array()
## Each: {color: String, path: PackedVector2Array, length: float (<= 0 = auto), pins: PackedStringArray,
## type: String ("normal", "elastic" or "ghost")}
var ropes: Array[Dictionary] = []
## Each: {over: int, under: int, at: Vector2} (rope indices).
var crossings: Array[Dictionary] = []
## A known solution, for automated checks (never shown to the player). Each step:
## {rope: int, end: int (0 = path start, 1 = path end), path: PackedVector2Array} - drag that
## pin through the points in order, then let go.
var solution: Array[Dictionary] = []
var errors: PackedStringArray = PackedStringArray()


static func from_file(path: String) -> LevelData:
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		var missing: LevelData = LevelData.new()
		missing.errors.append("can't open %s" % path)
		return missing
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if not parsed is Dictionary:
		var bad: LevelData = LevelData.new()
		bad.errors.append("%s is not a JSON object" % path)
		return bad
	return from_dict(parsed)


static func from_dict(d: Dictionary) -> LevelData:
	var level: LevelData = LevelData.new()
	if int(d.get("version", 0)) != FORMAT_VERSION:
		level.errors.append("version must be %d" % FORMAT_VERSION)
	level.id = str(d.get("id", ""))
	level.seed = int(d.get("seed", 0))
	level.hand_edited = bool(d.get("hand_edited", false))
	level.generator = str(d.get("generator", ""))
	level.difficulty = int(d.get("difficulty", 0))
	level.caption = str(d.get("caption", ""))

	var times: Array = d.get("star_times", [])
	if times.size() != 2 or float(times[0]) <= 0.0 or float(times[1]) <= float(times[0]):
		level.errors.append("star_times must be [3-star seconds, 2-star seconds], ascending")
	else:
		level.star_times = [float(times[0]), float(times[1])]

	var slot_list: Variant = d.get("slots", [])
	if not slot_list is Array:
		level.errors.append("slots must be a list of {color, at}")
		slot_list = []
	for sl in slot_list:
		var name: String = str(sl.get("color", ""))
		var at: Array = sl.get("at", [])
		if not COLORS.has(name) or at.size() != 2:
			level.errors.append("bad slot %s" % str(sl))
			continue
		var pos: Vector2 = Vector2(float(at[0]), float(at[1]))
		if not SLOT_AREA.has_point(pos):
			level.errors.append("slot at %s is off the board" % pos)
		for other in level.slots:
			if (other["at"] as Vector2).distance_to(pos) < SLOT_GAP:
				level.errors.append("slots at %s and %s overlap" % [other["at"], pos])
		level.slots.append({"color": name, "at": pos})

	for a in d.get("anchors", []):
		var at: Vector2 = Vector2(float(a[0]), float(a[1]))
		if not SLOT_AREA.has_point(at):
			level.errors.append("anchor at %s is off the board" % at)
		for sl in level.slots:
			if (sl["at"] as Vector2).distance_to(at) < ANCHOR_SLOT_GAP:
				level.errors.append("anchor at %s overlaps a slot" % at)
		level.anchors.append(at)

	var rope_list: Array = d.get("ropes", [])
	if rope_list.is_empty():
		level.errors.append("a level needs at least one rope")
	for k in rope_list.size():
		var r: Dictionary = rope_list[k]
		var color: String = str(r.get("color", ""))
		if not COLORS.has(color):
			level.errors.append("rope %d: unknown colour '%s'" % [k, color])
		var path: PackedVector2Array = PackedVector2Array()
		for p in r.get("path", []):
			path.append(Vector2(float(p[0]), float(p[1])))
		if path.size() < 2:
			level.errors.append("rope %d: path needs at least 2 points" % k)
		var pins: PackedStringArray = PackedStringArray(r.get("pins", ["standard", "standard"]))
		if pins.size() != 2:
			level.errors.append("rope %d: needs exactly 2 pins" % k)
		elif pins[0] == "fixed" and pins[1] == "fixed":
			level.errors.append("rope %d: only one end can be fixed" % k)
		for pin in pins:
			if not PIN_TYPES.has(pin):
				level.errors.append("rope %d: unknown pin type '%s'" % [k, pin])
		var length: Variant = r.get("length", "auto")
		var type: String = str(r.get("type", "normal"))
		if type == "ghost" and pins.has("fixed"):
			level.errors.append("rope %d: a ghost rope can't have a fixed end" % k)
		if not type in ["normal", "elastic", "ghost"]:
			level.errors.append("rope %d: unknown type '%s'" % [k, type])
		level.ropes.append({
			"type": type,
			"color": color,
			"path": path,
			"length": -1.0 if length is String else float(length),
			"pins": pins,
		})
		# Every pin needs a slot of its colour somewhere.
		var free: int = 0
		for sl in level.slots:
			if sl["color"] == color:
				free += 1
		var needed: int = 0
		for other in rope_list:
			if str(other.get("color", "")) == color:
				needed += 2 - Array(other.get("pins", [])).count("fixed")
		if free < needed:
			level.errors.append("rope %d: %d %s pins but only %d %s slots" % [k, needed, color, free, color])

	for c in d.get("crossings", []):
		var over: int = int(c.get("over", -1))
		var under: int = int(c.get("under", -1))
		var at: Array = c.get("at", [])
		if over < 0 or under < 0 or over >= level.ropes.size() or under >= level.ropes.size() or over == under or at.size() != 2:
			level.errors.append("bad crossing %s" % str(c))
			continue
		level.crossings.append({"over": over, "under": under, "at": Vector2(float(at[0]), float(at[1]))})
	for step in d.get("solution", []):
		var rope: int = int(step.get("rope", -1))
		var end: String = str(step.get("end", ""))
		var path: PackedVector2Array = PackedVector2Array()
		for p in step.get("path", []):
			path.append(Vector2(float(p[0]), float(p[1])))
		if rope < 0 or rope >= level.ropes.size() or not end in ["start", "end"] or path.is_empty():
			level.errors.append("bad solution step %s" % str(step))
			continue
		level.solution.append({"rope": rope, "end": 0 if end == "start" else 1, "path": path})
	return level


## Default rope length for `color`: the two slots of that colour furthest apart, times
## `slack`. 0 if there are fewer than two.
func auto_length(color: String, slack: float) -> float:
	var best: float = 0.0
	for i in slots.size():
		for j in range(i + 1, slots.size()):
			if slots[i]["color"] == color and slots[j]["color"] == color:
				best = maxf(best, (slots[i]["at"] as Vector2).distance_to(slots[j]["at"]))
	return best * slack


## auto_length for one rope; a fixed end also counts, measured to its colour's furthest slot.
func rope_auto_length(rope: Dictionary, slack: float) -> float:
	var best: float = auto_length(rope["color"], slack)
	var end: int = Array(rope["pins"]).find("fixed")
	if end >= 0:
		var at: Vector2 = rope["path"][0 if end == 0 else -1]
		for sl in slots:
			if sl["color"] == rope["color"]:
				best = maxf(best, at.distance_to(sl["at"]) * slack)
	return best


func is_valid() -> bool:
	return errors.is_empty()


func to_dict() -> Dictionary:
	var rope_list: Array = []
	for r in ropes:
		var path: Array = []
		for p: Vector2 in r["path"]:
			path.append([snappedf(p.x, 0.1), snappedf(p.y, 0.1)])
		rope_list.append({
			"color": r["color"],
			"length": "auto" if r["length"] <= 0.0 else r["length"],
			"pins": Array(r["pins"]),
			"type": r.get("type", "normal"),
			"path": path,
		})
	var slot_list: Array = []
	for sl in slots:
		var at: Vector2 = sl["at"]
		slot_list.append({"color": sl["color"], "at": [snappedf(at.x, 0.1), snappedf(at.y, 0.1)]})
	var cross_list: Array = []
	for c in crossings:
		var at: Vector2 = c["at"]
		cross_list.append({"over": c["over"], "under": c["under"], "at": [snappedf(at.x, 0.1), snappedf(at.y, 0.1)]})
	var steps: Array = []
	for step in solution:
		var path: Array = []
		for p: Vector2 in step["path"]:
			path.append([snappedf(p.x, 0.1), snappedf(p.y, 0.1)])
		steps.append({"rope": step["rope"], "end": "start" if step["end"] == 0 else "end", "path": path})
	var out: Dictionary = {
		"version": FORMAT_VERSION,
		"id": id,
		"seed": seed,
		"hand_edited": hand_edited,
		"generator": generator,
		"difficulty": difficulty,
		"star_times": star_times,
		"slots": slot_list,
		"ropes": rope_list,
		"crossings": cross_list,
		"solution": steps,
	}
	if not anchors.is_empty():
		var studs: Array = []
		for a in anchors:
			studs.append([snappedf(a.x, 0.1), snappedf(a.y, 0.1)])
		out["anchors"] = studs
	return out


func save(path: String) -> Error:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify(to_dict(), "  ", false) + "\n")
	return OK
