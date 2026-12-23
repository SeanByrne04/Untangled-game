class_name Consent
extends Node
## Google UMP consent. Asks on first launch (the form shows only where the law needs it),
## and can re-open the form from Settings -> Privacy options. Fail safe: without the UMP
## plugin nothing is shown, privacy options are not offered, and ads are NOT allowed in
## release builds (debug builds allow the fake ads). ADMOB_PLUGIN_NOTE: names below are
## assumed until the plugin is installed (docs/android-setup.md); adjust here only.

signal state_changed

const SINGLETON: String = "UMP"

var can_request_ads: bool = false
var _plugin: Object = null
var _options_required: bool = false


func _ready() -> void:
	start()


## Pure rule, tested: ads may be requested when consent allows it, or in a debug build with
## no UMP plugin (fake ads only).
static func ads_allowed(plugin: bool, ump_says_ok: bool, debug: bool) -> bool:
	return ump_says_ok if plugin else debug


func start() -> void:
	if not Engine.has_singleton(SINGLETON):
		can_request_ads = ads_allowed(false, false, OS.is_debug_build())
		state_changed.emit()
		return
	_plugin = Engine.get_singleton(SINGLETON)
	if _plugin.has_signal("consent_info_updated"):
		_plugin.connect("consent_info_updated", _refresh)
	_call("request_consent_info_update", [])


func privacy_options_required() -> bool:
	return _plugin != null and _options_required


func show_privacy_options() -> void:
	if privacy_options_required():
		_call("show_privacy_options_form", [])


func _refresh() -> void:
	can_request_ads = ads_allowed(true, bool(_call("can_request_ads", [])), false)
	_options_required = bool(_call("is_privacy_options_required", []))
	state_changed.emit()
	if _call("is_consent_form_available", []) == true and not can_request_ads:
		_call("load_and_show_consent_form_if_required", [])


func _call(method: String, args: Array) -> Variant:
	if _plugin != null and _plugin.has_method(method):
		return _plugin.callv(method, args)
	return null
