extends Node
## Autoload "AdManager" (ads-admob-godot skill). Game code only calls:
##   on_level_won(level_number, milestone) - counts the win; an interstitial may become due.
##   show_due_interstitial() - when the player leaves the win card; shows it if due.
##   show_rewarded_cosmetic(cosmetic_id) - answers with cosmetic_reward_granted / rewarded_closed.
##   set_banner_visible(on)
## Pacing (config/ads_config.json, player-promises): only after a won level, at least
## wins_between_interstitials wins AND min_seconds_between_interstitials apart, never on a
## milestone level, never at app start. Remove Ads (Store.ads_removed) stops banners and
## interstitials; rewarded cosmetic ads stay available.

signal cosmetic_reward_granted(cosmetic_id: String)
signal rewarded_closed(cosmetic_id: String, granted: bool)
signal interstitial_closed

const CONFIG_PATH: String = "res://config/ads_config.json"

var wins_between: int = 3
var min_seconds: float = 150.0
var banner_enabled: bool = true
var provider: FakeAdProvider

var _wins: int = 0
## Seconds (engine time) of the last interstitial; none yet = start of the session, so the
## first one also waits min_seconds.
var _last_shown: float = 0.0
var _due: bool = false
var _banner_wanted: bool = false
var _pending_cosmetic: String = ""
## Tests can set the clock.
var now_override: float = -1.0


func _ready() -> void:
	_load_config()
	provider = FakeAdProvider.new()
	add_child(provider)
	provider.interstitial_closed.connect(func() -> void: interstitial_closed.emit())
	provider.rewarded_finished.connect(_on_rewarded_finished)
	var store: Node = get_node_or_null("/root/Store")
	if store != null:
		store.ads_removed_changed.connect(func(_r: bool) -> void: _apply_banner())


func _load_config() -> void:
	var f: FileAccess = FileAccess.open(CONFIG_PATH, FileAccess.READ)
	if f == null:
		return
	var cfg: Variant = JSON.parse_string(f.get_as_text())
	if cfg is Dictionary:
		wins_between = int(cfg.get("wins_between_interstitials", wins_between))
		min_seconds = float(cfg.get("min_seconds_between_interstitials", min_seconds))
		banner_enabled = bool(cfg.get("banner_enabled", banner_enabled))


func ads_removed() -> bool:
	var store: Node = get_node_or_null("/root/Store")
	return store != null and store.ads_removed


func now() -> float:
	return now_override if now_override >= 0.0 else Time.get_ticks_msec() / 1000.0


func on_level_won(_level_number: int, milestone: bool) -> void:
	_wins += 1
	_due = not ads_removed() and not milestone and _wins >= wins_between and now() - _last_shown >= min_seconds


func is_interstitial_due() -> bool:
	return _due


## Shows the interstitial if one is due (call when the player leaves the win card).
## Returns true if one is shown.
func show_due_interstitial() -> bool:
	if not _due or ads_removed():
		_due = false
		return false
	_due = false
	_wins = 0
	_last_shown = now()
	provider.show_interstitial()
	return true


func show_rewarded_cosmetic(cosmetic_id: String) -> void:
	_pending_cosmetic = cosmetic_id
	provider.show_rewarded()


func _on_rewarded_finished(granted: bool) -> void:
	var id: String = _pending_cosmetic
	_pending_cosmetic = ""
	if granted:
		cosmetic_reward_granted.emit(id)
	rewarded_closed.emit(id, granted)


func set_banner_visible(on: bool) -> void:
	_banner_wanted = on
	_apply_banner()


func is_banner_visible() -> bool:
	return provider.is_banner_visible()


func _apply_banner() -> void:
	provider.set_banner_visible(_banner_wanted and banner_enabled and not ads_removed())
