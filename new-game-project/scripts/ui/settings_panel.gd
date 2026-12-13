class_name SettingsPanel
extends Control
## Settings: music, sound and haptics toggles, plus Privacy options and Restore purchase
## (placeholders until ads and the store are in - Phase 7).

signal closed
## A toggle changed (Game applies it to sound, music and haptics).
signal changed

const CARD_SIZE: Vector2 = Vector2(580, 760)

var progress: Progress
var _toggles: Dictionary = {}


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false


func _ready() -> void:
	size = Vector2(Level.VIEW_SIZE.x, maxf(Level.VIEW_SIZE.y, get_viewport_rect().size.y))
	var card: Vector2 = (size - CARD_SIZE) * 0.5
	add_child(UiStyle.label("Settings", card + Vector2(0, 30), Vector2(CARD_SIZE.x, 60), 46))
	var y: float = card.y + 120.0
	for key in ["music", "sound", "haptics"]:
		var b: Button = UiStyle.button("", Vector2(card.x + 50, y), Vector2(CARD_SIZE.x - 100, 80), UiStyle.NEUTRAL, UiStyle.TEXT, 32)
		b.pressed.connect(_toggle.bind(key))
		add_child(b)
		_toggles[key] = b
		y += 100.0
	var privacy: Button = UiStyle.button("Privacy options", Vector2(card.x + 50, y), Vector2(CARD_SIZE.x - 100, 70), UiStyle.NEUTRAL, UiStyle.TEXT, 28)
	privacy.disabled = true  # Phase 7: UMP consent form
	add_child(privacy)
	y += 86.0
	var restore: Button = UiStyle.button("Restore purchase", Vector2(card.x + 50, y), Vector2(CARD_SIZE.x - 100, 70), UiStyle.NEUTRAL, UiStyle.TEXT, 28)
	restore.disabled = true  # Phase 7: Google Play Billing
	add_child(restore)
	if OS.is_debug_build():
		var dbg: Button = UiStyle.button("", Vector2(card.x + 50, card.y + CARD_SIZE.y + 20), Vector2(CARD_SIZE.x - 100, 64), Color("#fff1c2"), UiStyle.TEXT, 26)
		dbg.pressed.connect(_toggle.bind("debug_all_open"))
		add_child(dbg)
		_toggles["debug_all_open"] = dbg
	var done: Button = UiStyle.button("Done", Vector2(card.x + (CARD_SIZE.x - 240) * 0.5, card.y + CARD_SIZE.y - 110), Vector2(240, 84), UiStyle.PRIMARY, Color.WHITE)
	done.pressed.connect(close)
	add_child(done)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), UiStyle.DIM)
	draw_style_box(UiStyle.card_box(), Rect2((size - CARD_SIZE) * 0.5, CARD_SIZE))


func open(p: Progress) -> void:
	progress = p
	_refresh()
	visible = true


func close() -> void:
	visible = false
	if progress != null:
		progress.save()
	closed.emit()


func is_on(key: String) -> bool:
	match key:
		"debug_all_open":
			return progress.debug_all_open
		"music":
			return progress.music_on
		"sound":
			return progress.sound_on
		_:
			return progress.haptics_on


func _toggle(key: String) -> void:
	match key:
		"music":
			progress.music_on = not progress.music_on
		"sound":
			progress.sound_on = not progress.sound_on
		"haptics":
			progress.haptics_on = not progress.haptics_on
		"debug_all_open":
			progress.debug_all_open = not progress.debug_all_open
	Haptics.enabled = progress.haptics_on
	_refresh()
	changed.emit()


func _refresh() -> void:
	for key in _toggles:
		var name: String = "Debug: all levels open" if key == "debug_all_open" else key.capitalize()
		(_toggles[key] as Button).text = "%s: %s" % [name, "On" if is_on(key) else "Off"]
