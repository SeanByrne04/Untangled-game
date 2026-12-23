class_name LooksPanel
extends Control
## The cosmetics screen (roadmap 6.1): board, ropes, pins and win effect. Tap an owned look
## to use it; a locked one says how to get it - win a milestone level, or watch one
## rewarded ad (opt-in, cosmetics only - player-promises).

signal closed
## The player picked a look (Game re-applies Look and saves).
signal changed
## The player asked to watch a rewarded ad for this look.
signal ad_requested(cosmetic_id: String)

const ITEM_SIZE: Vector2 = Vector2(150, 100)
const ROW_GAP: float = 190.0

var progress: Progress
var _buttons: Dictionary = {}


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false


func _ready() -> void:
	size = Vector2(Level.VIEW_SIZE.x, maxf(Level.VIEW_SIZE.y, get_viewport_rect().size.y))
	add_child(UiStyle.label("Looks", Vector2(0, 30), Vector2(size.x, 70), 50))
	var y: float = 130.0
	for kind in Cosmetics.KINDS:
		add_child(UiStyle.label(Cosmetics.KIND_NAMES[kind], Vector2(40, y), Vector2(400, 44), 32, UiStyle.TEXT, HORIZONTAL_ALIGNMENT_LEFT))
		var items: Array[Dictionary] = Cosmetics.of_kind(kind)
		var x: float = 40.0
		for it in items:
			var b: Button = UiStyle.button("", Vector2(x, y + 54.0), ITEM_SIZE, UiStyle.NEUTRAL, UiStyle.TEXT, 22)
			b.pressed.connect(_pressed.bind(it["id"]))
			add_child(b)
			_buttons[it["id"]] = b
			x += ITEM_SIZE.x + 12.0
		y += ROW_GAP
	var done: Button = UiStyle.button("Done", Vector2((size.x - 240) * 0.5, y + 10.0), Vector2(240, UiStyle.MIN_TAP), UiStyle.PRIMARY, Color.WHITE)
	done.pressed.connect(close)
	add_child(done)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), UiStyle.BOARD)


func open(p: Progress) -> void:
	progress = p
	refresh()
	visible = true


func close() -> void:
	visible = false
	closed.emit()


func refresh() -> void:
	if progress == null:
		return
	for id in _buttons:
		var b: Button = _buttons[id]
		var it: Dictionary = Cosmetics.item(id)
		var state: String
		var on: bool = Cosmetics.equipped(it["kind"], progress) == id
		if on:
			state = "In use"
		elif Cosmetics.is_owned(id, progress):
			state = "Tap to use"
		else:
			state = Cosmetics.unlock_hint(id, progress)
		b.text = "%s\n%s" % [it["name"], state]
		var box: StyleBoxFlat = (b.get_theme_stylebox("normal") as StyleBoxFlat).duplicate()
		box.border_color = UiStyle.PRIMARY
		box.set_border_width_all(4 if on else 0)
		b.add_theme_stylebox_override("normal", box)
		b.add_theme_color_override("font_color", UiStyle.TEXT if Cosmetics.is_owned(id, progress) else UiStyle.MUTED)


## What tapping a look does: use it, ask for an ad, or nothing (level unlock not reached).
func _pressed(id: String) -> void:
	var it: Dictionary = Cosmetics.item(id)
	if Cosmetics.is_owned(id, progress):
		progress.equipped[it["kind"]] = id
		refresh()
		changed.emit()
	elif it["unlock"] == "ad":
		ad_requested.emit(id)


## A rewarded ad finished: the look is the player's, and goes on.
func grant(id: String) -> void:
	if not progress.owned_cosmetics.has(id):
		progress.owned_cosmetics.append(id)
	progress.equipped[Cosmetics.item(id)["kind"]] = id
	refresh()
	changed.emit()
