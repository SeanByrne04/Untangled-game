class_name LevelCompletePanel
extends Control
## Level-complete screen: finish time, 1-3 stars, Replay, Next and Levels (home). Covers the board with a
## light dimmer; nothing here can fail or block progress (player-promises).

signal replay_pressed
signal next_pressed
signal home_pressed

const CARD_SIZE: Vector2 = Vector2(560, 600)
const CARD_COLOR: Color = Color("#ffffff")
const DIM_COLOR: Color = Color(0.1, 0.1, 0.1, 0.35)
const TEXT_COLOR: Color = Color("#222222")
const BUTTON_SIZE: Vector2 = Vector2(220, 96)

var _title: Label
var _time: Label
var _stars: StarRow
var _replay: Button
var _next: Button


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false


func _ready() -> void:
	var view: Vector2 = Vector2(Level.VIEW_SIZE.x, maxf(Level.VIEW_SIZE.y, get_viewport_rect().size.y))
	size = view
	var card_pos: Vector2 = (view - CARD_SIZE) * 0.5
	_title = _label(card_pos + Vector2(0, 50), 52)
	_time = _label(card_pos + Vector2(0, 130), 36)
	_stars = StarRow.new()
	_stars.position = card_pos + Vector2(0, 210)
	_stars.size = Vector2(CARD_SIZE.x, 100)
	_stars.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_stars)
	var y: float = card_pos.y + CARD_SIZE.y - BUTTON_SIZE.y - 130.0
	_replay = _button("Replay", Vector2(card_pos.x + 40.0, y), Color("#e9e6df"), TEXT_COLOR)
	_replay.pressed.connect(func() -> void: replay_pressed.emit())
	_next = _button("Next", Vector2(card_pos.x + CARD_SIZE.x - 40.0 - BUTTON_SIZE.x, y), Color("#3e7bfa"), Color.WHITE)
	_next.pressed.connect(func() -> void: next_pressed.emit())
	var home: Button = UiStyle.button("Levels", Vector2(card_pos.x + (CARD_SIZE.x - 220.0) * 0.5, card_pos.y + CARD_SIZE.y - 112.0),
		Vector2(220, UiStyle.MIN_TAP), CARD_COLOR, UiStyle.MUTED, 30)
	home.pressed.connect(func() -> void: home_pressed.emit())
	add_child(home)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), DIM_COLOR)
	var card: Rect2 = Rect2((size - CARD_SIZE) * 0.5, CARD_SIZE)
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = CARD_COLOR
	box.set_corner_radius_all(28)
	box.shadow_color = Color(0, 0, 0, 0.18)
	box.shadow_size = 18
	draw_style_box(box, card)


## Shows the panel for a finished level. `next_label` is the Next button's text.
func open(level_number: int, seconds: float, stars: int, next_label: String) -> void:
	_title.text = "Level %d complete!" % level_number
	_time.text = "Time %s" % Level.format_time(seconds)
	_stars.earned = stars
	_next.text = next_label
	visible = true
	queue_redraw()


func close() -> void:
	visible = false


func _label(pos: Vector2, font_size: int) -> Label:
	var label: Label = Label.new()
	label.position = Vector2(0, pos.y)
	label.size = Vector2(size.x, font_size + 20)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", TEXT_COLOR)
	add_child(label)
	return label


func _button(text: String, pos: Vector2, bg: Color, fg: Color) -> Button:
	var button: Button = Button.new()
	button.text = text
	button.position = pos
	button.size = BUTTON_SIZE
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size", 38)
	for state in ["font_color", "font_hover_color", "font_pressed_color"]:
		button.add_theme_color_override(state, fg)
	for state in ["normal", "hover", "pressed"]:
		var box: StyleBoxFlat = StyleBoxFlat.new()
		box.bg_color = bg if state == "normal" else bg.darkened(0.08 if state == "hover" else 0.16)
		box.set_corner_radius_all(22)
		button.add_theme_stylebox_override(state, box)
	add_child(button)
	return button
