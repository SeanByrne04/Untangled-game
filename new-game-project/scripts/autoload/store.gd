extends Node
## Autoload "Store": the one purchase, Remove Ads (EUR 1.99) - removes banners and
## interstitials for good, restorable (player-promises). Offered only in Settings.
## Until the Google Play Billing plugin is installed (roadmap 7.5), debug builds use a fake
## store that grants the purchase at once; release builds report the store as unavailable.

signal ads_removed_changed(removed: bool)
signal purchase_failed(reason: String)

const PRICE_TEXT: String = "EUR 1.99"
const SAVE_PATH: String = "user://store.cfg"

var ads_removed: bool = false
## Tests point this elsewhere.
var save_path: String = SAVE_PATH


func _ready() -> void:
	load_state()


func load_state() -> void:
	var cfg: ConfigFile = ConfigFile.new()
	ads_removed = cfg.load(save_path) == OK and bool(cfg.get_value("store", "ads_removed", false))


## True when purchases can be made (the fake store in debug builds for now).
func is_available() -> bool:
	return OS.is_debug_build()


func buy_remove_ads() -> void:
	if not is_available():
		purchase_failed.emit("The store isn't available yet.")
		return
	_set_removed(true)


## Restores Remove Ads on a new install (the real store asks Google Play; the fake one
## keeps what was bought on this device).
func restore_purchases() -> void:
	if not is_available():
		purchase_failed.emit("The store isn't available yet.")
		return
	load_state()
	ads_removed_changed.emit(ads_removed)


## Debug only: undo the fake purchase.
func debug_reset() -> void:
	_set_removed(false)


func _set_removed(on: bool) -> void:
	ads_removed = on
	var cfg: ConfigFile = ConfigFile.new()
	cfg.set_value("store", "ads_removed", on)
	cfg.save(save_path)
	ads_removed_changed.emit(on)
