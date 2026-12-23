class_name PausePanel
extends Control
## Pause menu: Resume, Restart, How to play (optional - it never opens by itself,
## player-promises) and Levels (back to the home screen). The level timer stops while open.

signal resume_pressed
signal restart_pressed
signal home_pressed

const CARD_SIZE: Vector2 = Vector2(540, 580)
const HOW_TO_PLAY: String = "Drag the pins to untangle the ropes.\n\nPut every pin in a slot of its colour, with no ropes crossing, to finish the level.\n\nA rope you drag goes over the ropes it crosses. To free a rope trapped underneath, drag its end back the way it came.\n\nThe timer only decides your stars - take as long as you like."

var _menu: Array[Control] = []
var _help: Array[Control] = []


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false


func _ready() -> void:
	size = Vector2(Level.VIEW_SIZE.x, maxf(Level.VIEW_SIZE.y, get_viewport_rect().size.y))
	var card: Vector2 = (size - CARD_SIZE) * 0.5
	var bw: float = CARD_SIZE.x - 120.0
	_menu.append(UiStyle.label("Paused", card + Vector2(0, 30), Vector2(CARD_SIZE.x, 60), 46))
	var y: float = card.y + 130.0
	for entry in [["Resume", resume_pressed, UiStyle.PRIMARY, Color.WHITE], ["Restart", restart_pressed, UiStyle.NEUTRAL, UiStyle.TEXT],
			["How to play", null, UiStyle.NEUTRAL, UiStyle.TEXT], ["Levels", home_pressed, UiStyle.NEUTRAL, UiStyle.TEXT]]:
		var b: Button = UiStyle.button(entry[0], Vector2(card.x + 60, y), Vector2(bw, 86), entry[2], entry[3])
		if entry[1] == null:
			b.pressed.connect(_show_help.bind(true))
		else:
			var sig: Signal = entry[1]
			b.pressed.connect(func() -> void: sig.emit())
		_menu.append(b)
		y += 104.0
	var text: Label = UiStyle.label(HOW_TO_PLAY, card + Vector2(40, 30), Vector2(CARD_SIZE.x - 80, CARD_SIZE.y - 160), 28)
	text.position.x = card.x + 40.0
	_help.append(text)
	var back: Button = UiStyle.button("Back", Vector2(card.x + (CARD_SIZE.x - 220) * 0.5, card.y + CARD_SIZE.y - 112), Vector2(220, UiStyle.MIN_TAP), UiStyle.PRIMARY, Color.WHITE)
	back.pressed.connect(_show_help.bind(false))
	_help.append(back)
	for c in _menu + _help:
		add_child(c)
	_show_help(false)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), UiStyle.DIM)
	draw_style_box(UiStyle.card_box(), Rect2((size - CARD_SIZE) * 0.5, CARD_SIZE))


func open() -> void:
	_show_help(false)
	visible = true


func close() -> void:
	visible = false


func is_showing_help() -> bool:
	return visible and _help[0].visible


func _show_help(on: bool) -> void:
	for c in _menu:
		c.visible = not on
	for c in _help:
		c.visible = on
