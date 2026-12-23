extends Node
## Autoload "Store": the one purchase, Remove Ads (EUR 1.99) - removes banners and
## interstitials for good, restorable (player-promises). Offered only in Settings.
## With the Google Play Billing plugin the purchase is real; without it debug builds use a
## fake store that grants at once, and release builds report the store unavailable and never
## grant (fail safe). Plugin names below are assumed until it is installed (docs/android-setup.md).

signal ads_removed_changed(removed: bool)
signal purchase_failed(reason: String)

const PRICE_TEXT: String = "EUR 1.99"
## Placeholder: must equal the in-app product id created in Play Console.
const PRODUCT_ID: String = "remove_ads"
const BILLING_SINGLETON: String = "GodotGooglePlayBilling"
const SAVE_PATH: String = "user://store.cfg"

var ads_removed: bool = false
## Tests point this elsewhere.
var save_path: String = SAVE_PATH


var _billing: Object = null
var _connected: bool = false


func _ready() -> void:
	load_state()
	if Engine.has_singleton(BILLING_SINGLETON):
		_billing = Engine.get_singleton(BILLING_SINGLETON)
		_billing.connect("connected", func() -> void:
			_connected = true
			_billing.call("queryPurchases", "inapp"))
		_billing.connect("disconnected", func() -> void: _connected = false)
		_billing.connect("query_purchases_response", func(r: Variant) -> void: on_purchases(_purchases_of(r)))
		_billing.connect("purchases_updated", func(list: Array) -> void: on_purchases(list))
		_billing.connect("purchase_error", func(_code: int, msg: String) -> void: purchase_failed.emit(msg))
		_billing.call("startConnection")


## Pure and tested: do these purchase dictionaries include a completed Remove Ads?
## (Play Billing purchase_state 1 = purchased; 2 = pending, which does not count.)
static func owns_remove_ads(purchases: Array) -> bool:
	for p in purchases:
		if p is Dictionary and int(p.get("purchase_state", 0)) == 1 and PRODUCT_ID in (p.get("products", p.get("skus", [])) as Array):
			return true
	return false


func on_purchases(purchases: Array) -> void:
	if owns_remove_ads(purchases):
		_set_removed(true)
		for p in purchases:
			if p is Dictionary and not bool(p.get("is_acknowledged", false)) and _billing != null:
				_billing.call("acknowledgePurchase", p.get("purchase_token", ""))


func _purchases_of(r: Variant) -> Array:
	if r is Dictionary:
		return r.get("purchases", [])
	return r if r is Array else []


func load_state() -> void:
	var cfg: ConfigFile = ConfigFile.new()
	ads_removed = cfg.load(save_path) == OK and bool(cfg.get_value("store", "ads_removed", false))


## True when purchases can be made: connected to Google Play, or the fake store (debug, no plugin).
func is_available() -> bool:
	if _billing != null:
		return _connected
	return OS.is_debug_build()


func buy_remove_ads() -> void:
	if not is_available():
		purchase_failed.emit("The store isn't available yet.")
		return
	if _billing != null:
		_billing.call("purchase", PackedStringArray([PRODUCT_ID]))
		return
	_set_removed(true)


## Restores Remove Ads on a new install (the real store asks Google Play; the fake one
## keeps what was bought on this device).
func restore_purchases() -> void:
	if not is_available():
		purchase_failed.emit("The store isn't available yet.")
		return
	if _billing != null:
		_billing.call("queryPurchases", "inapp")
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
