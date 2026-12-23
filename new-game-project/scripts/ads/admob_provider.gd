class_name AdMobProvider
extends Node
## Real ads behind the same interface as FakeAdProvider, talking to the AdMob Godot plugin
## singleton. Fail safe: with no plugin (editor, desktop, a release build missing it) or no
## ad consent every call is a no-op that still answers (interstitial closes, rewarded is
## not granted), so game logic never waits on an ad that cannot show.
## ASSUMPTION (unverified until the plugin is installed, see docs/android-setup.md): the
## singleton is named SINGLETON and exposes load_banner/show_banner/hide_banner,
## load_interstitial/show_interstitial, load_rewarded/show_rewarded and the signals
## interstitial_closed and rewarded_earned / rewarded_closed. Adjust the names here only.

signal interstitial_closed
signal rewarded_finished(granted: bool)

const SINGLETON: String = "AdMob"

## Google's test units from config/ads_config.json (never real IDs here).
var units: Dictionary = {}
## Set by AdManager once consent allows requesting ads.
var can_request: bool = false

var _plugin: Object = null
var _banner_on: bool = false
var _earned: bool = false


static func plugin_present() -> bool:
	return Engine.has_singleton(SINGLETON)


func _ready() -> void:
	if plugin_present():
		_plugin = Engine.get_singleton(SINGLETON)
		_connect("interstitial_closed", func() -> void: interstitial_closed.emit())
		_connect("rewarded_earned", func() -> void: _earned = true)
		_connect("rewarded_closed", func() -> void:
			var granted: bool = _earned
			_earned = false
			rewarded_finished.emit(granted))


func is_live() -> bool:
	return _plugin != null and can_request


func set_can_request(on: bool) -> void:
	can_request = on
	set_banner_visible(_banner_on)


func set_banner_visible(on: bool) -> void:
	_banner_on = on
	if not is_live():
		return
	if on:
		_call("load_banner", [units.get("banner", "")])
		_call("show_banner", [])
	else:
		_call("hide_banner", [])


func is_banner_visible() -> bool:
	return _banner_on and is_live()


func show_interstitial() -> void:
	if not is_live():
		interstitial_closed.emit.call_deferred()
		return
	_call("load_interstitial", [units.get("interstitial", "")])
	_call("show_interstitial", [])


func show_rewarded() -> void:
	if not is_live():
		rewarded_finished.emit.call_deferred(false)
		return
	_earned = false
	_call("load_rewarded", [units.get("rewarded", "")])
	_call("show_rewarded", [])


func _call(method: String, args: Array) -> void:
	if _plugin != null and _plugin.has_method(method):
		_plugin.callv(method, args)


func _connect(sig: String, cb: Callable) -> void:
	if _plugin != null and _plugin.has_signal(sig):
		_plugin.connect(sig, cb)
