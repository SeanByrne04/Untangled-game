class_name FakeAdProvider
extends CanvasLayer
## Stand-in for the AdMob plugin in the editor, desktop and tests (ads-admob-godot skill):
## a grey "Test banner" in the banner strip, and plain full-screen test cards for
## interstitials and rewarded ads, each with an honest close button.

signal interstitial_closed
signal rewarded_finished(granted: bool)

const BANNER_COLOR: Color = Color("#d9d9d9")
const REWARD_SECONDS: float = 2.0

## Headless tests set this: ads finish at once (rewarded ones grant if auto_grant).
var instant: bool = false
var auto_grant: bool = true

var _banner: Control
var _overlay: Control
var _countdown: float = 0.0
var _claim: Button
var _rewarded_open: bool = false


func _ready() -> void:
	layer = 100
	var h: float = maxf(Level.VIEW_SIZE.y, get_viewport().get_visible_rect().size.y)
	_banner = ColorRect.new()
	(_banner as ColorRect).color = BANNER_COLOR
	_banner.position = Vector2(0, h - Level.BANNER_RESERVE + 20.0)
	_banner.size = Vector2(Level.VIEW_SIZE.x, Level.BANNER_RESERVE - 20.0)
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner.add_child(UiStyle.label("Test banner", Vector2.ZERO, _banner.size, 26, Color("#777777")))
	_banner.visible = false
	add_child(_banner)


func set_banner_visible(on: bool) -> void:
	_banner.visible = on


func is_banner_visible() -> bool:
	return _banner.visible


func show_interstitial() -> void:
	if instant:
		interstitial_closed.emit.call_deferred()
		return
	_open_overlay("Test ad", "This is where a full-screen ad would show.")
	var close: Button = UiStyle.button("Close", Vector2(Level.VIEW_SIZE.x - 200, 40), Vector2(170, 70), Color.WHITE, UiStyle.TEXT, 30)
	close.pressed.connect(func() -> void:
		_close_overlay()
		interstitial_closed.emit())
	_overlay.add_child(close)


func show_rewarded() -> void:
	if instant:
		rewarded_finished.emit.call_deferred(auto_grant)
		return
	_open_overlay("Test rewarded ad", "Watch to unlock the look. No reward if you close early.")
	_rewarded_open = true
	_countdown = REWARD_SECONDS
	var close: Button = UiStyle.button("No thanks", Vector2(40, 40), Vector2(220, 70), Color.WHITE, UiStyle.TEXT, 30)
	close.pressed.connect(func() -> void: _finish_rewarded(false))
	_overlay.add_child(close)
	_claim = UiStyle.button("Get reward", Vector2((Level.VIEW_SIZE.x - 300) * 0.5, 760), Vector2(300, 90), UiStyle.PRIMARY, Color.WHITE, 34)
	_claim.disabled = true
	_claim.pressed.connect(func() -> void: _finish_rewarded(true))
	_overlay.add_child(_claim)


func _process(delta: float) -> void:
	if _rewarded_open and _countdown > 0.0:
		_countdown -= delta
		_claim.text = "Get reward" if _countdown <= 0.0 else "Get reward (%d)" % ceili(_countdown)
		_claim.disabled = _countdown > 0.0


func _finish_rewarded(granted: bool) -> void:
	_rewarded_open = false
	_close_overlay()
	rewarded_finished.emit(granted)


func _open_overlay(title: String, body: String) -> void:
	_close_overlay()
	var h: float = maxf(Level.VIEW_SIZE.y, get_viewport().get_visible_rect().size.y)
	var bg: ColorRect = ColorRect.new()
	bg.color = Color("#5b5b66")
	bg.size = Vector2(Level.VIEW_SIZE.x, h)
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	bg.add_child(UiStyle.label(title, Vector2(0, 420), Vector2(Level.VIEW_SIZE.x, 80), 52, Color.WHITE))
	bg.add_child(UiStyle.label(body, Vector2(60, 520), Vector2(Level.VIEW_SIZE.x - 120, 160), 30, Color("#e0e0e8")))
	_overlay = bg
	add_child(bg)


func _close_overlay() -> void:
	if _overlay != null:
		_overlay.queue_free()
		_overlay = null
