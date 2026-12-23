class_name SettingsPanel
extends Control
## Settings: music, sound and haptics toggles, plus Privacy options and Restore purchase
## (Privacy options is disabled unless the consent form can be re-opened).

signal closed
## A toggle changed (Game applies it to sound, music and haptics).
signal changed

const CARD_SIZE: Vector2 = Vector2(580, 850)

var progress: Progress
var _toggles: Dictionary = {}
var _remove_ads: Button
var _restore: Button


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false


func _ready() -> void:
	size = Vector2(Level.VIEW_SIZE.x, maxf(Level.VIEW_SIZE.y, get_viewport_rect().size.y))
	var card: Vector2 = (size - CARD_SIZE) * 0.5
	add_child(UiStyle.label("Settings", card + Vector2(0, 30), Vector2(CARD_SIZE.x, 60), 46))
	var y: float = card.y + 120.0
	for key in ["music", "sound", "haptics"]:
		var b: Button = UiStyle.button("", Vector2(card.x + 50, y), Vector2(CARD_SIZE.x - 100, UiStyle.MIN_TAP), UiStyle.NEUTRAL, UiStyle.TEXT, 32)
		b.pressed.connect(_toggle.bind(key))
		add_child(b)
		_toggles[key] = b
		y += 100.0
	_remove_ads = UiStyle.button("", Vector2(card.x + 50, y), Vector2(CARD_SIZE.x - 100, UiStyle.MIN_TAP), UiStyle.NEUTRAL, UiStyle.TEXT, 28)
	_remove_ads.pressed.connect(func() -> void:
		var store: Node = get_node_or_null("/root/Store")
		if store != null:
			store.buy_remove_ads()
		_refresh())
	add_child(_remove_ads)
	y += 100.0
	var privacy: Button = UiStyle.button("Privacy options", Vector2(card.x + 50, y), Vector2(CARD_SIZE.x - 100, UiStyle.MIN_TAP), UiStyle.NEUTRAL, UiStyle.TEXT, 28)
	var ads: Node = get_node_or_null("/root/AdManager")
	privacy.disabled = true
	if ads != null:
		var sync: Callable = func() -> void: privacy.disabled = not ads.consent.privacy_options_required()
		sync.call()
		privacy.pressed.connect(ads.show_privacy_options)
		ads.consent.state_changed.connect(sync)
	add_child(privacy)
	y += 100.0
	_restore = UiStyle.button("Restore purchase", Vector2(card.x + 50, y), Vector2(CARD_SIZE.x - 100, UiStyle.MIN_TAP), UiStyle.NEUTRAL, UiStyle.TEXT, 28)
	_restore.pressed.connect(func() -> void:
		var store: Node = get_node_or_null("/root/Store")
		if store != null:
			store.restore_purchases()
		_refresh())
	add_child(_restore)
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
	var store: Node = get_node_or_null("/root/Store")
	var available: bool = store != null and store.is_available()
	if store != null and store.ads_removed:
		_remove_ads.text = "Ads removed - thank you!"
		_remove_ads.disabled = true
	else:
		_remove_ads.text = "Remove ads (%s)" % (store.PRICE_TEXT if store != null else "")
		_remove_ads.disabled = not available
	_restore.disabled = not available
	for key in _toggles:
		var name: String = "Debug: all levels open" if key == "debug_all_open" else key.capitalize()
		(_toggles[key] as Button).text = "%s: %s" % [name, "On" if is_on(key) else "Off"]
