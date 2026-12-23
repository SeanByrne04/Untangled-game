class_name HomeScreen
extends Control
## Main menu: title, total stars, Settings, the scrollable level path and a Play button
## that continues at the first level not yet won. The bottom strip stays empty for the
## banner (Level.BANNER_RESERVE).

signal level_chosen(index: int)
signal settings_pressed
signal looks_pressed

const TOP_BAR: float = 176.0
const PLAY_BAR: float = 140.0

var path: LevelPath
var progress: Progress
var level_count: int = 0

var _stars: Label
var _play: Button


func _ready() -> void:
	# The whole visible screen: taller phones get a longer level path.
	var view: Vector2 = Vector2(Level.VIEW_SIZE.x, maxf(Level.VIEW_SIZE.y, get_viewport_rect().size.y))
	size = view
	mouse_filter = Control.MOUSE_FILTER_STOP
	var w: float = Level.VIEW_SIZE.x
	add_child(UiStyle.label("Rope Untangle", Vector2(0, 10), Vector2(w, 64), 50))
	_stars = UiStyle.label("", Vector2(28, 82), Vector2(300, UiStyle.MIN_TAP), 28, UiStyle.MUTED, HORIZONTAL_ALIGNMENT_LEFT)
	add_child(_stars)
	var gear: Button = UiStyle.button("Settings", Vector2(w - 190, 82), Vector2(166, UiStyle.MIN_TAP), UiStyle.NEUTRAL, UiStyle.TEXT, 26)
	gear.pressed.connect(func() -> void: settings_pressed.emit())
	add_child(gear)
	var looks: Button = UiStyle.button("Looks", Vector2(w - 330, 82), Vector2(126, UiStyle.MIN_TAP), UiStyle.NEUTRAL, UiStyle.TEXT, 26)
	looks.pressed.connect(func() -> void: looks_pressed.emit())
	add_child(looks)
	path = LevelPath.new()
	path.position = Vector2(0, TOP_BAR)
	path.size = Vector2(w, view.y - TOP_BAR - PLAY_BAR - Level.BANNER_RESERVE)
	path.level_chosen.connect(func(i: int) -> void: level_chosen.emit(i))
	add_child(path)
	_play = UiStyle.button("Play", Vector2(110, view.y - Level.BANNER_RESERVE - PLAY_BAR + 22),
		Vector2(w - 220, 96), UiStyle.PRIMARY, Color.WHITE, 40)
	_play.pressed.connect(func() -> void: level_chosen.emit(progress.next_unplayed(level_count)))
	add_child(_play)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), UiStyle.BOARD)


## Shows the path for `count` levels and the player's progress.
func refresh(count: int, p: Progress) -> void:
	level_count = count
	progress = p
	path.setup(count, p)
	_stars.text = "Stars %d / %d" % [p.total_stars(), count * 3]
	var next: int = p.next_unplayed(count)
	var all_done: bool = count > 0 and p.is_won(count - 1) and next == count - 1
	_play.text = "Play again" if all_done else "Play  Level %d" % (next + 1)
